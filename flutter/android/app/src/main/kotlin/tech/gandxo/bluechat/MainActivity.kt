package tech.gandxo.bluechat

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private lateinit var bridge: NearbyBridge
    private var pendingPermissionResult: MethodChannel.Result? = null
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
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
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
        private val LOCATION = Manifest.permission.ACCESS_FINE_LOCATION
    }
}
