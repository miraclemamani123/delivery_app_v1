package com.example.app_delivey

import android.content.Context
import android.os.BatteryManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity (y no FlutterActivity) porque local_auth muestra el
// diálogo de huella/rostro con un Fragment. El canal de batería sigue igual.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Canal propio (sin paquetes): nivel de batería del repartidor.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BATTERY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getBatteryLevel" -> {
                        val level = batteryLevel()
                        if (level != null) {
                            result.success(level)
                        } else {
                            result.error("UNAVAILABLE", "No se pudo leer el nivel de batería.", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Porcentaje de batería (0-100) o null si el sistema no lo informa. */
    private fun batteryLevel(): Int? {
        val manager = getSystemService(Context.BATTERY_SERVICE) as? BatteryManager ?: return null
        val level = manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        // Algunos emuladores o equipos devuelven Integer.MIN_VALUE o 0 si no hay dato.
        return if (level in 1..100) level else null
    }

    companion object {
        private const val BATTERY_CHANNEL = "quillaexpress/bateria"
    }
}
