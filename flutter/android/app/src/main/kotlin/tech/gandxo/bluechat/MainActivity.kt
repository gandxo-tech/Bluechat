package tech.gandxo.bluechat

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.location.LocationManager
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var bridge: NearbyBridge
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingNotificationResult: MethodChannel.Result? = null
    private var pendingLocationResult: MethodChannel.Result? = null
    private var lastPermissionResult: Map<String, Any?> = emptyMap<String, Any?>()

    private fun summary(denied: List<String>): Map<String, Any?> = mapOf(
        "granted" to denied.isEmpty(),
        "missing" to denied,
        "permanentlyDenied" to denied.any { !ActivityCompat.shouldShowRequestPermissionRationale(this, it) },
        "bluetooth" to bridge.bluetoothEnabled(),
        "location" to bridge.locationEnabled(),
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        bridge = NearbyBridge(applicationContext)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tech.gandxo.bluechat/nearby")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermissions" -> {
                        val missing = bridge.requiredPermissions().filter { !bridge.granted(it) }
                        if (missing.isEmpty()) {
                            result.success(summary(emptyList()))
                        } else {
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                missing.toTypedArray(),
                                PERMISSION_REQUEST,
                            )
                        }
                    }
                    "openSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    }
                    "lastPermissionResult" -> result.success(lastPermissionResult)
                    else -> bridge.handle(call, result)
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "tech.gandxo.bluechat/nearby/events")
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                        bridge.sink = events
                    }

                    override fun onCancel(arguments: Any?) {
                        bridge.sink = null
                    }
                },
            )

        configureComfort(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tech.gandxo.bluechat/veille")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(veilleStatus())
                    "configure" -> {
                        val name = call.argument<String>("name") ?: "Bluechat"
                        val hello = call.argument<String>("hello")
                        VeilleService.prefs(applicationContext).edit()
                            .putString(VeilleService.NAME, name)
                            .apply {
                                if (hello != null) putString(VeilleService.HELLO, hello)
                            }
                            .apply()
                        result.success(veilleStatus())
                    }
                    "start" -> {
                        val level = call.argument<String>("level") ?: "normale"
                        VeilleService.prefs(applicationContext).edit()
                            .putString(VeilleService.LEVEL, level)
                            .putLong(VeilleService.PAUSED_UNTIL, 0L)
                            .putBoolean(VeilleService.LOW_BATTERY, false)
                            .apply()
                        VeilleService.ensure(applicationContext)
                        result.success(veilleStatus())
                    }
                    "stop" -> {
                        VeilleService.stop(applicationContext)
                        result.success(veilleStatus())
                    }
                    "pause" -> {
                        val until = call.argument<Number>("until")?.toLong() ?: 0L
                        VeilleService.pause(applicationContext, until)
                        result.success(veilleStatus())
                    }
                    "resume" -> {
                        VeilleService.endPause(applicationContext)
                        VeilleService.ensure(applicationContext)
                        result.success(veilleStatus())
                    }
                    "setBoot" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        VeilleService.prefs(applicationContext).edit()
                            .putBoolean(VeilleService.BOOT, enabled)
                            .apply()
                        result.success(veilleStatus())
                    }
                    "drainQueue" -> {
                        val rows = VeilleService.drainQueue(applicationContext)
                        result.success(rows)
                    }
                    "requestNotifications" -> {
                        if (Build.VERSION.SDK_INT < 33 ||
                            ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS,
                            ) == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(true)
                        } else {
                            pendingNotificationResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                NOTIFICATION_REQUEST,
                            )
                        }
                    }
                    "openNotificationSettings" -> {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    }
                    "openBatterySettings" -> {
                        val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        openSafely(intent)
                        result.success(null)
                    }
                    "openAutostartSettings" -> {
                        openAutostart()
                        result.success(null)
                    }
                    "takeOpenVeille" -> {
                        val open = openVeille
                        openVeille = false
                        result.success(open)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun configureComfort(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tech.gandxo.bluechat/comfort")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "notify" -> {
                        showMessageNotification(
                            call.argument<String>("title") ?: "Bluechat",
                            call.argument<String>("body") ?: "Nouveau message",
                        )
                        result.success(null)
                    }
                    "location" -> requestOrSendLocation(result)
                    "openMap" -> {
                        val lat = call.argument<Number>("lat")?.toDouble()
                        val lng = call.argument<Number>("lng")?.toDouble()
                        if (lat != null && lng != null) {
                            openSafely(
                                Intent(
                                    Intent.ACTION_VIEW,
                                    Uri.parse("geo:$lat,$lng?q=$lat,$lng"),
                                ),
                            )
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun showMessageNotification(title: String, body: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    "bluechat_messages",
                    "Messages Bluechat",
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            )
        }
        val intent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val pending = PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(this, "bluechat_messages")
            .setSmallIcon(android.R.drawable.ic_dialog_email)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(pending)
            .build()
        manager.notify(7301, notification)
    }

    private fun requestOrSendLocation(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(lastLocation())
            return
        }
        pendingLocationResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION),
            LOCATION_REQUEST,
        )
    }

    private fun lastLocation(): Map<String, Any?>? {
        val manager = getSystemService(LOCATION_SERVICE) as LocationManager
        val location = manager.getLastKnownLocation(LocationManager.NETWORK_PROVIDER)
            ?: manager.getLastKnownLocation(LocationManager.GPS_PROVIDER)
            ?: return null
        return mapOf("lat" to location.latitude, "lng" to location.longitude)
    }

    private fun veilleStatus(): Map<String, Any?> {
        val prefs = VeilleService.prefs(applicationContext)
        val until = prefs.getLong(VeilleService.PAUSED_UNTIL, 0L)
        return mapOf(
            "level" to (prefs.getString(VeilleService.LEVEL, "aucune") ?: "aucune"),
            "pausedUntil" to until,
            "boot" to prefs.getBoolean(VeilleService.BOOT, false),
            "atRange" to VeilleService.atRange,
            "lowBattery" to prefs.getBoolean(VeilleService.LOW_BATTERY, false),
            "battery" to prefs.getInt("battery", 100),
            "charging" to prefs.getBoolean("charging", false),
            "running" to VeilleService.running,
            "notifications" to (Build.VERSION.SDK_INT < 33 ||
                ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS,
                ) == PackageManager.PERMISSION_GRANTED),
            "pending" to VeilleService.pendingCount(applicationContext),
        )
    }

    private fun openSafely(intent: Intent) {
        try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Exception) {
            openAppSettings()
        }
    }

    private fun openAppSettings() {
        startActivity(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    private fun openAutostart() {
        val intents = listOf(
            Intent().setComponent(
                android.content.ComponentName(
                    "com.miui.securitycenter",
                    "com.miui.permcenter.autostart.AutoStartManagementActivity",
                ),
            ),
            Intent().setComponent(
                android.content.ComponentName(
                    "com.transsion.phonemaster",
                    "com.itel.autostart.AutoStartActivity",
                ),
            ),
            Intent().setComponent(
                android.content.ComponentName(
                    "com.transsion.phonemaster",
                    "com.transsion.phonemaster.autostart.AutoStartActivity",
                ),
            ),
            Intent().setComponent(
                android.content.ComponentName(
                    "com.coloros.safecenter",
                    "com.coloros.safecenter.permission.startup.StartupAppListActivity",
                ),
            ),
        )
        for (intent in intents) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                return
            } catch (_: Exception) {
            }
        }
        openAppSettings()
    }

    override fun onStart() {
        super.onStart()
        openVeille = openVeille || intent?.getBooleanExtra("open_veille", false) == true
        openEndpoint = intent?.getStringExtra("open_endpoint") ?: openEndpoint
        VeilleService.setAppVisible(applicationContext, true)
    }

    override fun onStop() {
        VeilleService.setAppVisible(applicationContext, false)
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("open_veille", false)) openVeille = true
        intent.getStringExtra("open_endpoint")?.let { openEndpoint = it }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == LOCATION_REQUEST) {
            if (grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            ) {
                pendingLocationResult?.success(lastLocation())
            } else {
                pendingLocationResult?.success(null)
            }
            pendingLocationResult = null
            return
        }
        if (requestCode == NOTIFICATION_REQUEST) {
            pendingNotificationResult?.success(
                grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED,
            )
            pendingNotificationResult = null
            return
        }
        if (requestCode != PERMISSION_REQUEST) return
        val denied = mutableListOf<String>()
        permissions.forEachIndexed { index, permission ->
            if (grantResults.getOrNull(index) != PackageManager.PERMISSION_GRANTED) {
                denied.add(permission)
            }
        }
        // Android 11 et avant : la localisation doit aussi être allumée.
        if (denied.isEmpty() && bridge.locationEnabled().not() && bridge.needsLocationService()) {
            lastPermissionResult = summary(emptyList()) + mapOf("location" to false)
        } else {
            lastPermissionResult = summary(denied)
        }
        pendingPermissionResult?.success(lastPermissionResult)
        pendingPermissionResult = null
    }

    override fun onDestroy() {
        bridge.sink = null
        super.onDestroy()
    }

    companion object {
        private const val PERMISSION_REQUEST = 4311
        private const val NOTIFICATION_REQUEST = 4312
        private const val LOCATION_REQUEST = 4313

        /** Le bouton « Régler » de la notification demande l'écran Veille. */
        @Volatile
        private var openVeille = false

        @Volatile
        private var openEndpoint: String? = null
    }
}
