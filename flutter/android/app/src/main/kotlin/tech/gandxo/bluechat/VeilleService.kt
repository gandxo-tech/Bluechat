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

        @Volatile
        var running = false
            private set

        fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        fun canWatch(context: Context): Boolean {
            val prefs = prefs(context)
            if (prefs.getString(LEVEL, "normale") == "aucune") return false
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
            val file = File(context.filesDir, QUEUE)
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
            val line = "$endpointId|${Base64.encodeToString(bytes, Base64.NO_WRAP)}\n"
            try {
                File(filesDir, QUEUE).appendText(line)
            } catch (_: Exception) {
            }
        }

        override fun onPayloadTransferUpdate(endpointId: String, update: PayloadTransferUpdate) {}
    }

    private val lifecycle = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(endpointId: String, info: ConnectionInfo) {
            // On accepte la connexion : le contenu reste chiffré pour l'app.
            if (client != null && canWatch(this@VeilleService)) {
                client?.acceptConnection(endpointId, payloadCallback)
            }
        }

        override fun onConnectionResult(endpointId: String, resolution: ConnectionResolution) {
            if (!resolution.status.isSuccess) return
            sendHello(endpointId)
        }

        override fun onDisconnected(endpointId: String) {}
    }

    private val discovery = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(endpointId: String, info: DiscoveredEndpointInfo) {}
        override fun onEndpointLost(endpointId: String) {}
    }

    override fun onCreate() {
        super.onCreate()
        prefs = prefs(this)
        createChannel()
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_BATTERY_CHANGED)
            addAction(Intent.ACTION_POWER_CONNECTED)
            addAction(Intent.ACTION_POWER_DISCONNECTED)
        }
        ContextCompat.registerReceiver(
            this,
            powerReceiver,
            filter,
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        running = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForegroundCompat()
        when (intent?.action) {
            ACTION_STOP -> {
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
            stopEverything()
            stopSelf()
            return START_NOT_STICKY
        }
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
        val level = prefs.getString(LEVEL, "normale") ?: "normale"
        nearbyOn = true
        connections.startAdvertising(
            name,
            NearbyBridge.SERVICE_ID,
            lifecycle,
            AdvertisingOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build(),
        )
        connections.startDiscovery(
            NearbyBridge.SERVICE_ID,
            discovery,
            DiscoveryOptions.Builder().setStrategy(Strategy.P2P_CLUSTER).build(),
        )
        if (level == "eco") scheduleEcoWindow()
    }

    private fun scheduleEcoWindow() {
        handler.postDelayed(
            object : Runnable {
                override fun run() {
                    if (!nearbyOn) return
                    stopNearby()
                    handler.postDelayed({ if (canWatch(this@VeilleService)) startNearby() }, ECO_CYCLE_MS - ECO_WINDOW_MS)
                }
            },
            ECO_WINDOW_MS,
        )
    }

    private fun stopNearby() {
        nearbyOn = false
        handler.removeCallbacksAndMessages(null)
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
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_veille)
            .setContentTitle("Bluechat")
            .setContentText(
                if (low) "Veille en pause : batterie faible. Reprise au branchement."
                else "Bluechat veille. Vos messages arrivent.",
            )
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

    private fun startForegroundCompat() {
        val note = notification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(NOTIFICATION_ID, note)
        }
    }
}
