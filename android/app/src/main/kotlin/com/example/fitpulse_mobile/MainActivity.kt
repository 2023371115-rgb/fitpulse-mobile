package com.example.fitpulse_mobile

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val sensors by lazy { SensorBridge(applicationContext) }
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Canal que usa lib/services/home_widget_service.dart para actualizar el widget.
        MethodChannel(messenger, "fitpulse/widget").setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    FitPulseWidget.save(applicationContext, call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
                    result.success(true)
                }
                "clear" -> {
                    FitPulseWidget.clear(applicationContext)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // Sensores reales del teléfono (lib/wearable/phone_sensors.dart).
        MethodChannel(messenger, "fitpulse/sensors").setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> result.success(sensors.available())
                "snapshot" -> result.success(sensors.snapshot())
                "requestPermissions" -> {
                    val keys = (call.arguments as? List<*>)?.mapNotNull { it as? String } ?: emptyList()
                    val missing = sensors.permissionsFor(keys)
                    if (missing.isEmpty() || Build.VERSION.SDK_INT < 23) {
                        sensors.start()
                        result.success(true)
                    } else if (pendingPermission != null) {
                        result.success(false)
                    } else if (Build.VERSION.SDK_INT >= 23) {
                        pendingPermission = result
                        requestPermissions(missing.toTypedArray(), PERMISSIONS_REQUEST)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Pasos en tiempo real para la pantalla de inicio (lib/wearable/phone_sensors.dart).
        EventChannel(messenger, "fitpulse/steps").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sensors.onPendingSteps = { steps -> runOnUiThread { events.success(steps) } }
                events.success(sensors.pendingSteps())
            }

            override fun onCancel(arguments: Any?) {
                sensors.onPendingSteps = null
            }
        })

        // Notificaciones del sistema (lib/services/system_notifier.dart).
        MethodChannel(messenger, "fitpulse/notify").setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                    val shown = Notifier.show(
                        applicationContext,
                        (args["id"] as? Number)?.toInt() ?: 0,
                        args["title"] as? String ?: "FitPulse",
                        args["body"] as? String ?: "",
                    )
                    result.success(shown)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSIONS_REQUEST) return
        sensors.start()
        pendingPermission?.success(grantResults.isNotEmpty() && grantResults.all { it == android.content.pm.PackageManager.PERMISSION_GRANTED })
        pendingPermission = null
    }

    override fun onResume() {
        super.onResume()
        sensors.start()
    }

    override fun onPause() {
        sensors.stop()
        super.onPause()
    }

    companion object {
        private const val PERMISSIONS_REQUEST = 4711
    }
}
