// lib/services/battery_service.dart

import 'package:flutter/services.dart';

/// Nivel de batería del celular por un MethodChannel propio (sin paquetes).
///
/// El lado nativo está en android/app/src/main/kotlin/.../MainActivity.kt
/// (BatteryManager). En Windows, Linux, iOS y en las pruebas no hay quien
/// responda el canal: [batteryLevel] devuelve null y la app sigue igual.
class BatteryService {
  static const MethodChannel channel = MethodChannel('quillaexpress/bateria');

  const BatteryService._();

  /// Porcentaje de 0 a 100, o null si la plataforma no lo soporta o no hay dato.
  static Future<int?> batteryLevel() async {
    try {
      final level = await channel.invokeMethod<int>('getBatteryLevel');
      if (level == null || level < 0 || level > 100) return null;
      return level;
    } on MissingPluginException {
      // Plataforma sin el canal (escritorio, iOS, pruebas).
      return null;
    } on PlatformException {
      // El canal existe pero no hay dato (result.error) o no conoce el método.
      return null;
    }
  }
}
