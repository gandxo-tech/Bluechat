package tech.gandxo.bluechat

import android.Manifest
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Base64
import androidx.core.content.ContextCompat
import com.google.android.gms.nearby.Nearby
import com.google.android.gms.nearby.connection.AdvertisingOptions
import com.google.android.gms.nearby.connection.ConnectionInfo
import com.google.android.gms.nearby.connection.ConnectionLifecycleCallback
import com.google.android.gms.nearby.connection.ConnectionResolution
import com.google.android.gms.nearby.connection.ConnectionsClient
import com.google.android.gms.nearby.connection.DiscoveredEndpointInfo
import com.google.android.gms.nearby.connection.DiscoveryOptions
import com.google.android.gms.nearby.connection.EndpointDiscoveryCallback
import com.google.android.gms.nearby.connection.Payload
import com.google.android.gms.nearby.connection.PayloadCallback
import com.google.android.gms.nearby.connection.PayloadTransferUpdate
import com.google.android.gms.nearby.connection.Strategy
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Pont vers l'API Nearby Connections de Google : Bluetooth classique et
 * Bluetooth basse consommation, sans appairage manuel et sans internet.
 */
class NearbyBridge(private val context: Context) {

    companion object {
        const val SERVICE_ID = "tech.gandxo.bluechat"

        /** Canal séparé pour le transfert entre deux téléphones. */
        const val TRANSFER_SERVICE_ID = "tech.gandxo.bluechat.transfer"
        private val STRATEGY: Strategy = Strategy.P2P_CLUSTER

        /** Nearby arrête publicité et recherche après un moment : on les relance. */
        const val RENEW_MS = 4 * 60 * 1000L
    }

    private val client: ConnectionsClient = Nearby.getConnectionsClient(context)
    private val main = Handler(Looper.getMainLooper())

    var sink: EventChannel.EventSink? = null

    private var advertising = false
    private var discovering = false
    private var advertisingName = ""
    private var serviceId = SERVICE_ID
    private val endpoints = linkedMapOf<String, String>()

    /** Connexions lancées par ce téléphone : il doit aussi accepter. */
    private val outgoing = mutableSetOf<String>()
    private val connected = linkedMapOf<String, String>()

    private val renew = object : Runnable {
        override fun run() {
            renewNow()
            if (advertising || discovering) main.postDelayed(this, RENEW_MS)
        }
    }

    /** Relance publicité et recherche sans toucher aux connexions. */
    private fun renewNow() {
        if (!advertising && !discovering) return
        if (advertising) {
            val options = AdvertisingOptions.Builder().setStrategy(STRATEGY).build()
            client.startAdvertising(advertisingName, serviceId, lifecycle, options)
                .addOnFailureListener { error ->
                    emit("error", mapOf("step" to "advertising", "message" to error.message))
                }
        }
        if (discovering) {
            val options = DiscoveryOptions.Builder().setStrategy(STRATEGY).build()
            client.startDiscovery(serviceId, discoveryCallback, options)
                .addOnFailureListener { error ->
                    emit("error", mapOf("step" to "discovery", "message" to error.message))
                }
        }
    }

    private fun emit(type: String, data: Map<String, Any?> = emptyMap()) {
        val payload = HashMap<String, Any?>()
        payload["type"] = type
        payload.putAll(data)
        main.post { sink?.success(payload) }
    }

    private val payloadCallback = object : PayloadCallback() {
        override fun onPayloadReceived(endpointId: String, payload: Payload) {
            if (payload.type != Payload.Type.BYTES) return
            val bytes = payload.asBytes() ?: return
            emit(
                "payload",
                mapOf(
                    "id" to endpointId,
                    "data" to Base64.encodeToString(bytes, Base64.NO_WRAP),
                ),
            )
        }

        override fun onPayloadTransferUpdate(endpointId: String, update: PayloadTransferUpdate) {
            // Les messages texte arrivent d'un bloc : rien à suivre ici.
        }
    }

    private val lifecycle = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(endpointId: String, info: ConnectionInfo) {
            endpoints[endpointId] = info.endpointName
            // Nearby exige acceptConnection des DEUX côtés pour recevoir les
            // blocs. Sans cela, celui qui appelle ne recevait jamais l'accusé
            // de réception ni les réponses.
            if (endpointId in outgoing) {
                client.acceptConnection(endpointId, payloadCallback)
                    .addOnFailureListener { error ->
                        emit("error", mapOf("step" to "accept", "message" to error.message))
                    }
            }
            emit(
                "connectionInitiated",
                mapOf(
                    "id" to endpointId,
                    "name" to info.endpointName,
                    "incoming" to info.isIncomingConnection,
                    "code" to info.authenticationDigits,
                ),
            )
        }

        override fun onConnectionResult(endpointId: String, resolution: ConnectionResolution) {
            outgoing.remove(endpointId)
            if (resolution.status.isSuccess) {
                val name = endpoints[endpointId] ?: "Appareil"
                connected[endpointId] = name
                emit("connected", mapOf("id" to endpointId, "name" to name))
            } else {
                emit(
                    "connectionFailed",
                    mapOf("id" to endpointId, "code" to resolution.status.statusCode),
                )
                client.disconnectFromEndpoint(endpointId)
            }
        }

        override fun onDisconnected(endpointId: String) {
            endpoints.remove(endpointId)
            connected.remove(endpointId)
            outgoing.remove(endpointId)
            emit("disconnected", mapOf("id" to endpointId))
        }
    }

    private val discoveryCallback = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(endpointId: String, info: DiscoveredEndpointInfo) {
            endpoints[endpointId] = info.endpointName
            emit(
                "endpointFound",
                mapOf("id" to endpointId, "name" to info.endpointName),
            )
        }

        override fun onEndpointLost(endpointId: String) {
            endpoints.remove(endpointId)
            emit("endpointLost", mapOf("id" to endpointId))
        }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val name = call.argument<String>("name")?.take(24)?.ifBlank { "Bluechat" } ?: "Bluechat"
                start(name, SERVICE_ID)
                result.success(status())
            }
            "startTransfer" -> {
                val name = call.argument<String>("name")?.take(32)?.ifBlank { "Bluechat" } ?: "Bluechat"
                start(name, TRANSFER_SERVICE_ID)
                result.success(status())
            }
            "stop" -> {
                stop()
                result.success(null)
            }
            "connect" -> {
                val id = call.argument<String>("id")
                if (id == null) {
                    result.error("missing-id", "Identifiant manquant", null)
                } else {
                    connect(id)
                    result.success(null)
                }
            }
            "accept" -> {
                val id = call.argument<String>("id")
                if (id == null) {
                    result.error("missing-id", "Identifiant manquant", null)
                } else {
                    accept(id)
                    result.success(null)
                }
            }
            "reject" -> {
                val id = call.argument<String>("id")
                if (id != null) client.rejectConnection(id)
                result.success(null)
            }
            "disconnect" -> {
                val id = call.argument<String>("id")
                if (id != null) client.disconnectFromEndpoint(id)
                result.success(null)
            }
            "send" -> {
                val id = call.argument<String>("id")
                val data = call.argument<String>("data")
                if (id == null || data == null) {
                    result.error("missing-data", "Message incomplet", null)
                    return
                }
                try {
                    val bytes = Base64.decode(data, Base64.NO_WRAP)
                    // Répond seulement quand Nearby confirme l'envoi : la file
                    // d'attente sait ainsi qu'un bloc n'est pas parti.
                    client.sendPayload(id, Payload.fromBytes(bytes))
                        .addOnSuccessListener { result.success(null) }
                        .addOnFailureListener { error ->
                            emit("sendFailed", mapOf("id" to id, "message" to error.message))
                            result.error("send-failed", error.message, null)
                        }
                } catch (error: Exception) {
                    result.error("send-failed", error.message, null)
                }
            }
            "status" -> result.success(status())
            "permissions" -> result.success(permissionState())
            "requiredPermissions" -> result.success(requiredPermissions())
            else -> result.notImplemented()
        }
    }

    private fun start(name: String, service: String) {
        advertisingName = name
        serviceId = service
        // Relance la publicité et la découverte sans couper les connexions.
        if (advertising || discovering) {
            client.stopAdvertising()
            client.stopDiscovery()
            advertising = false
            discovering = false
        }
        main.removeCallbacks(renew)

        val advertisingOptions = AdvertisingOptions.Builder().setStrategy(STRATEGY).build()
        advertising = true
        client.startAdvertising(name, serviceId, lifecycle, advertisingOptions)
            .addOnFailureListener { error ->
                advertising = false
                emit("error", mapOf("step" to "advertising", "message" to error.message))
            }

        val discoveryOptions = DiscoveryOptions.Builder().setStrategy(STRATEGY).build()
        discovering = true
        client.startDiscovery(serviceId, discoveryCallback, discoveryOptions)
            .addOnFailureListener { error ->
                discovering = false
                emit("error", mapOf("step" to "discovery", "message" to error.message))
            }
        main.postDelayed(renew, RENEW_MS)
    }

    private fun stop() {
        main.removeCallbacks(renew)
        client.stopAdvertising()
        client.stopDiscovery()
        client.stopAllEndpoints()
        advertising = false
        discovering = false
        endpoints.clear()
        outgoing.clear()
        connected.clear()
    }

    private fun connect(endpointId: String) {
        outgoing.add(endpointId)
        client.requestConnection(advertisingName.ifBlank { "Bluechat" }, endpointId, lifecycle)
            .addOnFailureListener { error ->
                outgoing.remove(endpointId)
                emit("error", mapOf("step" to "connection", "message" to error.message))
            }
    }

    private fun accept(endpointId: String) {
        client.acceptConnection(endpointId, payloadCallback)
            .addOnFailureListener { error ->
                emit("error", mapOf("step" to "accept", "message" to error.message))
            }
    }

    fun status(): Map<String, Any?> = mapOf(
        "advertising" to advertising,
        "discovering" to discovering,
        "name" to advertisingName,
        "endpoints" to endpoints.map { mapOf("id" to it.key, "name" to it.value) },
        "connected" to connected.map { mapOf("id" to it.key, "name" to it.value) },
        "bluetooth" to bluetoothEnabled(),
        "location" to locationEnabled(),
        "sdk" to Build.VERSION.SDK_INT,
    )

    fun permissionState(): Map<String, Any?> {
        val required = requiredPermissions()
        val missing = required.filter { !granted(it) }
        return mapOf(
            "granted" to missing.isEmpty(),
            "missing" to missing,
            "bluetooth" to bluetoothEnabled(),
            "location" to locationEnabled(),
        )
    }

    fun requiredPermissions(): List<String> {
        val list = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            list += Manifest.permission.BLUETOOTH_SCAN
            list += Manifest.permission.BLUETOOTH_ADVERTISE
            list += Manifest.permission.BLUETOOTH_CONNECT
        } else {
            list += Manifest.permission.ACCESS_FINE_LOCATION
        }
        if (Build.VERSION.SDK_INT >= 33) {
            list += Manifest.permission.NEARBY_WIFI_DEVICES
        }
        return list
    }

    fun granted(permission: String): Boolean =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    fun bluetoothEnabled(): Boolean {
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter?.isEnabled == true
    }

    fun needsLocationService(): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.S

    fun locationEnabled(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val manager = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            return manager?.isLocationEnabled == true
        }
        return true
    }
}
