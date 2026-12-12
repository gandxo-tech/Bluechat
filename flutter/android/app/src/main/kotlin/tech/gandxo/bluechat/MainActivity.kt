package tech.gandxo.bluechat

import android.Manifest
import android.content.Intent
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

    private fun veilleStatus(): Map<String, Any?> {
        val prefs = VeilleService.prefs(applicationContext)
        val until = prefs.getLong(VeilleService.PAUSED_UNTIL, 0L)
        return mapOf(
            "level" to (prefs.getString(VeilleService.LEVEL, "normale") ?: "normale"),
            "pausedUntil" to until,
            "boot" to prefs.getBoolean(VeilleService.BOOT, true),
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
        VeilleService.setAppVisible(applicationContext, true)
    }

    override fun onStop() {
        VeilleService.setAppVisible(applicationContext, false)
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("open_veille", false)) openVeille = true
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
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

        /** Le bouton « Régler » de la notification demande l'écran Veille. */
        @Volatile
        private var openVeille = false
    }
}
