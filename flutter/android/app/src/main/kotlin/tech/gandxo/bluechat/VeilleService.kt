package tech.gandxo.bluechat

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Base64
import androidx.core.app.NotificationCompat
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
import java.io.File
import java.util.Calendar

/**
 * Veille de Bluechat : un service de premier plan qui garde la découverte
 * Bluetooth active quand l'application est fermée.
 *
 * Il accepte les connexions des contacts connus, garde les messages reçus
 * (déjà chiffrés) dans une file locale, et l'application les traite à la
 * réouverture. Aucun contenu n'est affiché dans la notification.
 */
class VeilleService : Service() {

    companion object {
        const val CHANNEL_ID = "bluechat-veille"
        const val NOTIFICATION_ID = 4242
        const val PREFS = "bluechat.veille"

        const val ACTION_START = "tech.gandxo.bluechat.veille.START"
        const val ACTION_STOP = "tech.gandxo.bluechat.veille.STOP"
        const val ACTION_SETTINGS = "tech.gandxo.bluechat.veille.SETTINGS"
        const val ACTION_ALARM = "tech.gandxo.bluechat.veille.ALARM"

        const val LEVEL = "level"
        const val NAME = "name"
        const val HELLO = "hello"
        const val PAUSED_UNTIL = "paused_until"
        const val BOOT = "boot"
        const val LOW_BATTERY = "low_battery_stopped"
        const val APP_VISIBLE = "app_visible"
        const val QUEUE = "veille-queue.txt"

        const val ECO_WINDOW_MS = 25_000L
        const val ECO_CYCLE_MS = 120_000L
        const val LOW_BATTERY_LIMIT = 15

        /** Recherche de 30 s quand personne n'est à portée. */
        const val FIRST_WINDOW_MS = 30_000L

        /** Repos qui grandit quand personne ne répond : de 30 s à 5 min. */
        const val FIRST_BACKOFF_MS = 30_000L
        const val MAX_BACKOFF_MS = 300_000L

        const val MESSAGE_CHANNEL_ID = "bluechat_messages"

        /** Texte de la notification permanente, selon le nombre d'appareils. */
        fun notificationText(count: Int, lowBattery: Boolean, paused: Boolean): String {
            if (lowBattery) return "Veille en pause : batterie faible. Reprise au branchement."
            if (paused) return "Veille en pause."
            return if (count == 0) "À portée : 0 appareil"
            else "À portée : $count appareil" + if (count > 1) "s" else ""
        }

        @Volatile
        var running = false
            private set

        fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        fun canWatch(context: Context): Boolean {
            val prefs = prefs(context)
            // Par défaut la veille est éteinte : rien ne démarre sans accord.
            if (prefs.getString(LEVEL, "aucune") == "aucune") return false
            val until = prefs.getLong(PAUSED_UNTIL, 0L)
            if (until > System.currentTimeMillis()) return false
            return true
        }

        /** Démarre le service si la veille est autorisée. */
        fun ensure(context: Context) {
            if (!canWatch(context)) return
            val intent = Intent(context, VeilleService::class.java).setAction(ACTION_START)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
                // Android peut refuser un démarrage depuis l'arrière-plan.
            }
        }

        fun stop(context: Context) {
            prefs(context).edit().putString(LEVEL, "aucune").apply()
            context.stopService(Intent(context, VeilleService::class.java))
        }

        /** Nombre d'appareils vus à portée, pour la notification. */
        @Volatile
        var atRange = 0
            private set

        fun atRange(context: Context): Int = atRange

        fun pause(context: Context, until: Long) {
            prefs(context).edit()
                .putLong(PAUSED_UNTIL, until)
                .putBoolean(LOW_BATTERY, false)
                .apply()
            context.stopService(Intent(context, VeilleService::class.java))
            val alarm = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pending = PendingIntent.getBroadcast(
                context,
                771,
                Intent(context, VeilleAlarmReceiver::class.java).setAction(ACTION_ALARM),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            try {
                alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, until, pending)
            } catch (_: Exception) {
            }
        }

        fun endPause(context: Context) {
            prefs(context).edit().putLong(PAUSED_UNTIL, 0L).apply()
        }

        /** L'application est visible : son propre pont Bluetooth prend la main. */
        fun setAppVisible(context: Context, visible: Boolean) {
            prefs(context).edit().putBoolean(APP_VISIBLE, visible).apply()
            val intent = Intent(context, VeilleService::class.java).setAction(ACTION_START)
            if (visible) {
                if (running) {
                    context.startService(intent)
                }
            } else {
                ensure(context)
            }
        }

        /** Messages reçus pendant la veille, encore chiffrés. */
        fun drainQueue(context: Context): List<Map<String, String>> {
            val source = File(context.filesDir, QUEUE)
            val tmp = File(context.filesDir, "veille-queue.tmp")
            // On renomme d'abord : on ne lit jamais le fichier pendant
            // qu'il peut être écrit.
            if (source.exists()) {
                source.renameTo(tmp)
            }
            val file = if (tmp.exists()) tmp else source
            if (!file.exists()) return emptyList()
            val rows = mutableListOf<Map<String, String>>()
            try {
                file.forEachLine { line ->
                    val cut = line.indexOf('|')
                    if (cut > 0) {
                        rows.add(
                            mapOf(
                                "id" to line.substring(0, cut),
                                "data" to line.substring(cut + 1),
                            ),
                        )
                    }
                }
            } catch (_: Exception) {
            }
            file.delete()
            return rows
        }

        fun pendingCount(context: Context): Int {
            val file = File(context.filesDir, QUEUE)
            if (!file.exists()) return 0
            return try {
                file.readLines().count { it.isNotBlank() }
            } catch (_: Exception) {
                0
            }
        }
    }

    private lateinit var prefs: SharedPreferences
    private val handler = Handler(Looper.getMainLooper())
    private var client: ConnectionsClient? = null
    private var nearbyOn = false
    private var discoveryOn = false
    private var backoff = FIRST_BACKOFF_MS

    /** Appareils vus pendant la recherche, et leur nom public. */
    private val seen = mutableSetOf<String>()
    private val names = mutableMapOf<String, String>()
    private val connected = mutableSetOf<String>()
    private val requested = mutableSetOf<String>()

    /** Un seul minuteur de recherche et un seul de repos à la fois. */
    private val windowRunnable = Runnable { onWindowEnd() }
    private val restRunnable = Runnable { if (nearbyOn && canWatch(this@VeilleService)) startDiscoveryNow() }
    private val renewRunnable = object : Runnable {
        override fun run() {
            if (!nearbyOn) return
            // Nearby expire la publicité et la recherche : on les relance.
            val connections = client ?: return
            val name = prefs.getString(NAME, "Bluechat")?.ifBlank { "Bluechat" } ?: "Bluechat"
            try {
                connections.startAdvertising(
                    name,
                    NearbyBridge.SERVICE_ID,
                    lifecycle,
                    AdvertisingOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build(),
                )
                if (!discoveryOn) startDiscoveryNow()
            } catch (_: Exception) {
            }
            handler.postDelayed(this, NearbyBridge.RENEW_MS)
        }
    }

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action != Intent.ACTION_SCREEN_ON) return
            // L'écran s'allume : on cherche tout de suite, sans attendre le repos.
            backoff = FIRST_BACKOFF_MS
            if (canWatch(this@VeilleService) && nearbyOn) startDiscoveryNow()
        }
    }

    private val powerReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_BATTERY_CHANGED -> checkBattery(intent)
                Intent.ACTION_POWER_CONNECTED -> {
                    prefs.edit().putBoolean(LOW_BATTERY, false).apply()
                    notifyState()
                    if (canWatch(this@VeilleService)) startNearby()
                }
                Intent.ACTION_POWER_DISCONNECTED -> checkBattery(null)
            }
        }
    }

    private val payloadCallback = object : PayloadCallback() {
        override fun onPayloadReceived(endpointId: String, payload: Payload) {
            if (payload.type != Payload.Type.BYTES) return
            val bytes = payload.asBytes() ?: return
            val text = try { String(bytes, Charsets.UTF_8) } catch (_: Exception) { "" }
            // Un hello reçu : on répond avec notre hello pour que l'autre
            // téléphone reconnaisse le contact et nous écrive.
            if (text.contains("\"k\":\"hello\"")) {
                if (!text.contains("\"reply\":true")) {
                    val hello = prefs.getString(HELLO, null)
                    if (hello != null) {
                        val reply = hello.replace("\"reply\":false", "\"reply\":true")
                        try {
                            client?.sendPayload(endpointId, Payload.fromBytes(reply.toByteArray()))
                        } catch (_: Exception) {
                        }
                    }
                }
                return
            }
            // On ne notifie et n'enfile que les vrais messages.
            val isControl = text.contains("\"k\":\"ack\"") ||
                text.contains("\"k\":\"relayAck\"") ||
                text.contains("\"k\":\"relay\"")
            if (isControl) return
            val line = "$endpointId|${Base64.encodeToString(bytes, Base64.NO_WRAP)}\n"
            try {
                val file = File(filesDir, QUEUE)
                // Borne la file : 200 entrées ou 1 Mo.
                if (file.exists() && (file.length() > 1_000_000 ||
                        file.readLines().size >= 200)) {
                    return
                }
                file.appendText(line)
            } catch (_: Exception) {
            }
            // La notification se fait côté Dart, après décodage.
        }

        override fun onPayloadTransferUpdate(endpointId: String, update: PayloadTransferUpdate) {}
    }

    private val lifecycle = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(endpointId: String, info: ConnectionInfo) {
            // On accepte la connexion : le contenu reste chiffré pour l'app.
            if (client != null && canWatch(this@VeilleService)) {
                names[endpointId] = info.endpointName
                client?.acceptConnection(endpointId, payloadCallback)
            }
        }

        override fun onConnectionResult(endpointId: String, resolution: ConnectionResolution) {
            requested.remove(endpointId)
            if (!resolution.status.isSuccess) return
            connected.add(endpointId)
            startDiscoveryNow()
            sendHello(endpointId)
            publishCount()
        }

        override fun onDisconnected(endpointId: String) {
            connected.remove(endpointId)
            requested.remove(endpointId)
            publishCount()
            if ((seen + connected).isEmpty()) startDiscoveryNow()
        }
    }

    private val discovery = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(endpointId: String, info: DiscoveredEndpointInfo) {
            names[endpointId] = info.endpointName
            val added = seen.add(endpointId)
            if (added) {
                // Quelqu'un est là : on cherche sans repos et on se connecte.
                backoff = FIRST_BACKOFF_MS
                handler.removeCallbacks(windowRunnable)
                handler.removeCallbacks(restRunnable)
                startDiscoveryNow()
                connect(endpointId)
                publishCount()
            }
        }

        override fun onEndpointLost(endpointId: String) {
            if (seen.remove(endpointId)) {
                publishCount()
                if ((seen + connected).isEmpty()) startDiscoveryNow()
            }
        }
    }

    private fun publishCount() {
        atRange = (seen + connected).size
        notifyState()
    }

    override fun onCreate() {
        super.onCreate()
        prefs = prefs(this)
        createChannel()
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_BATTERY_CHANGED)
            addAction(Intent.ACTION_POWER_CONNECTED)
            addAction(Intent.ACTION_POWER_DISCONNECTED)
            addAction(Intent.ACTION_SCREEN_ON)
        }
        ContextCompat.registerReceiver(
            this,
            powerReceiver,
            filter,
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        ContextCompat.registerReceiver(
            this,
            screenReceiver,
            IntentFilter(Intent.ACTION_SCREEN_ON),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        running = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                prefs.edit().putString(LEVEL, "aucune").apply()
                stopEverything()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_SETTINGS -> {
                val open = Intent(this, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    putExtra("open_veille", true)
                }
                startActivity(open)
            }
        }
        if (!canWatch(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        // Android 14+ : la permission Bluetooth doit être vérifiée avant le
        // service au premier plan.
        if (!hasBluetoothPermission()) {
            stopSelf()
            return START_NOT_STICKY
        }
        startForegroundCompat()
        // Un seul client Bluetooth à la fois : l'app visible garde la main.
        if (prefs.getBoolean(APP_VISIBLE, false)) {
            stopNearby()
        } else {
            startNearby()
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        handler.removeCallbacksAndMessages(null)
        stopNearby()
        try {
            unregisterReceiver(powerReceiver)
            unregisterReceiver(screenReceiver)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    // ------------------------------------------------------------------ Nearby

    private fun startNearby() {
        if (nearbyOn) return
        if (!canWatch(this)) return
        if (!hasBluetoothPermission()) return
        val bluetooth = (getSystemService(Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager)
            ?.adapter?.isEnabled == true
        if (!bluetooth) return
        val connections = client ?: Nearby.getConnectionsClient(this).also { client = it }
        val name = prefs.getString(NAME, "Bluechat")?.ifBlank { "Bluechat" } ?: "Bluechat"
        nearbyOn = true
        connections.startAdvertising(
            name,
            NearbyBridge.SERVICE_ID,
            lifecycle,
            AdvertisingOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build(),
        )
        startDiscoveryNow()
        handler.removeCallbacks(renewRunnable)
        handler.postDelayed(renewRunnable, NearbyBridge.RENEW_MS)
    }

    private fun connect(endpointId: String) {
        if (endpointId in connected || endpointId in requested) return
        val connections = client ?: return
        val name = prefs.getString(NAME, "Bluechat")?.ifBlank { "Bluechat" } ?: "Bluechat"
        requested.add(endpointId)
        try {
            connections.requestConnection(name, endpointId, lifecycle)
                .addOnFailureListener { requested.remove(endpointId) }
        } catch (_: Exception) {
            requested.remove(endpointId)
        }
    }

    /** Une fenêtre de recherche, puis un repos qui grandit si personne ne répond. */
    private fun startDiscoveryNow() {
        val connections = client ?: return
        if (!nearbyOn) return
        handler.removeCallbacks(windowRunnable)
        handler.removeCallbacks(restRunnable)
        if (!discoveryOn) {
            discoveryOn = true
            try {
                connections.startDiscovery(
                    NearbyBridge.SERVICE_ID,
                    discovery,
                    DiscoveryOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build(),
                )
            } catch (_: Exception) {
                discoveryOn = false
                return
            }
        }
        val eco = prefs.getString(LEVEL, "eco") == "eco"
        val window = if (eco) ECO_WINDOW_MS else FIRST_WINDOW_MS
        handler.postDelayed(windowRunnable, window)
    }

    private fun onWindowEnd() {
        if (!nearbyOn) return
        if ((seen + connected).isNotEmpty()) return
        stopDiscovery()
        val eco = prefs.getString(LEVEL, "eco") == "eco"
        val rest = if (eco) ECO_CYCLE_MS - ECO_WINDOW_MS else backoff
        if (!eco) backoff = (backoff * 2).coerceAtMost(MAX_BACKOFF_MS)
        handler.removeCallbacks(restRunnable)
        handler.postDelayed(restRunnable, rest)
    }

    private fun stopDiscovery() {
        if (!discoveryOn) return
        discoveryOn = false
        try {
            client?.stopDiscovery()
        } catch (_: Exception) {
        }
    }

    private fun stopNearby() {
        nearbyOn = false
        discoveryOn = false
        seen.clear()
        connected.clear()
        requested.clear()
        atRange = 0
        handler.removeCallbacks(windowRunnable)
        handler.removeCallbacks(restRunnable)
        handler.removeCallbacks(renewRunnable)
        val connections = client ?: return
        try {
            connections.stopAdvertising()
            connections.stopDiscovery()
            connections.stopAllEndpoints()
        } catch (_: Exception) {
        }
    }

    private fun sendHello(endpointId: String) {
        val hello = prefs.getString(HELLO, null) ?: return
        try {
            client?.sendPayload(endpointId, Payload.fromBytes(hello.toByteArray()))
        } catch (_: Exception) {
        }
    }

    private fun hasBluetoothPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_SCAN) ==
                PackageManager.PERMISSION_GRANTED &&
                ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_ADVERTISE) ==
                PackageManager.PERMISSION_GRANTED &&
                ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED
        }
        return ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
    }

    // -------------------------------------------------------------- Batterie

    private fun checkBattery(intent: Intent?) {
        val data = intent ?: registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        if (data == null) return
        val level = data.getIntExtra(BatteryManager.EXTRA_LEVEL, 100)
        val scale = data.getIntExtra(BatteryManager.EXTRA_SCALE, 100).coerceAtLeast(1)
        val percent = (level * 100 / scale)
        val charging = data.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ==
            BatteryManager.BATTERY_STATUS_CHARGING ||
            data.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ==
            BatteryManager.BATTERY_STATUS_FULL
        prefs.edit().putInt("battery", percent).putBoolean("charging", charging).apply()
        if (percent < LOW_BATTERY_LIMIT && !charging) {
            // On coupe le Bluetooth, pas la notification : le service reste
            // vivant pour reprendre dès le branchement, sans redémarrage
            // interdit depuis l'arrière-plan.
            prefs.edit().putBoolean(LOW_BATTERY, true).apply()
            stopNearby()
            notifyState()
        } else if (percent >= LOW_BATTERY_LIMIT || charging) {
            if (prefs.getBoolean(LOW_BATTERY, false)) {
                prefs.edit().putBoolean(LOW_BATTERY, false).apply()
                notifyState()
                if (canWatch(this@VeilleService)) startNearby()
            }
        }
    }

    private fun stopEverything() {
        handler.removeCallbacksAndMessages(null)
        stopNearby()
    }

    // ---------------------------------------------------------- Notification

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java)
        val existing = manager.getNotificationChannel(CHANNEL_ID)
        if (existing == null) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Veille Bluechat",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Garde le Bluetooth actif pour recevoir les messages."
                setShowBadge(false)
                enableLights(false)
                enableVibration(false)
                setSound(null, null)
            }
            manager.createNotificationChannel(channel)
        }
    }

    private fun notification(): Notification {
        val open = PendingIntent.getActivity(
            this,
            1,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getService(
            this,
            2,
            Intent(this, VeilleService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val settings = PendingIntent.getService(
            this,
            3,
            Intent(this, VeilleService::class.java).setAction(ACTION_SETTINGS),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val low = prefs.getBoolean(LOW_BATTERY, false)
        val count = (seen + connected).size
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_veille)
            .setContentTitle("Bluechat")
            .setContentText(notificationText(count, low, false))
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .addAction(0, "Arrêter", stop)
            .addAction(0, "Régler", settings)
            .build()
    }

    /** Met à jour la notification permanente sans son ni clignotement. */
    private fun notifyState() {
        if (!running) return
        try {
            val manager = getSystemService(NotificationManager::class.java)
            manager.notify(NOTIFICATION_ID, notification())
        } catch (_: Exception) {
        }
    }

    /**
     * Notification d'un message arrivé app fermée.
     *
     * Le contenu est chiffré sur ce téléphone : le titre donne le nom public
     * de l'appareil, le texte reste « Nouveau message ». Plusieurs messages
     * du même appareil se regroupent sous une seule notification.
     */
    private fun notifyMessage(endpointId: String) {
        if (prefs.getBoolean(APP_VISIBLE, false)) return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    MESSAGE_CHANNEL_ID,
                    "Messages Bluechat",
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            )
        }
        val name = names[endpointId]?.takeIf { it.isNotBlank() } ?: "Quelqu'un"
        val open = PendingIntent.getActivity(
            this,
            10,
                            Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra("open_endpoint", endpointId)
                putExtra("open_veille", true)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val note = NotificationCompat.Builder(this, MESSAGE_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_veille)
            .setContentTitle(name)
            .setContentText("Nouveau message")
            .setContentIntent(open)
            .setAutoCancel(true)
            .setGroup("bluechat-msg-$endpointId")
            .setOnlyAlertOnce(false)
            .build()
        try {
            manager.notify(endpointId.hashCode(), note)
        } catch (_: Exception) {
        }
    }

    private fun startForegroundCompat() {
        val note = notification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(NOTIFICATION_ID, note)
        }
    }
}
