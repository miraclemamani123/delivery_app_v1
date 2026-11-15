// lib/services/location_service.dart

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/geo_point.dart';

/// Resultado de pedir la ubicación.
enum LocationAccess {
  /// Hay permiso y la ubicación es precisa: se puede usar el GPS.
  granted,

  /// La plataforma no tiene GPS (Windows, Linux, pruebas) o el plugin falló.
  unsupported,

  /// El GPS del celular está apagado.
  serviceDisabled,

  /// La persona no dio el permiso (esta vez).
  denied,

  /// La persona marcó "No volver a preguntar": solo se cambia en Ajustes.
  deniedForever,

  /// Solo dio la ubicación aproximada y se necesita la precisa.
  reduced,
}

/// Lo que la app necesita del GPS. La implementación real usa geolocator;
/// las pruebas ponen una falsa en [LocationService.backend].
abstract class LocationBackend {
  /// Solo Android e iOS usan el GPS. En escritorio la app sigue como antes
  /// (tocar el mapa y la posición simulada).
  bool get isSupportedPlatform;
  Future<bool> isServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<LocationAccuracyStatus> accuracy();
  Future<bool> openLocationSettings();
  Future<bool> openAppSettings();
  Future<GeoPoint> currentPosition();
  Stream<GeoPoint> positionStream();
}

/// Implementación real con el paquete geolocator.
class GeolocatorBackend implements LocationBackend {
  const GeolocatorBackend();

  @override
  bool get isSupportedPlatform =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();

  @override
  Future<LocationPermission> requestPermission() => Geolocator.requestPermission();

  @override
  Future<LocationAccuracyStatus> accuracy() => Geolocator.getLocationAccuracy();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<GeoPoint> currentPosition() async {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    return (latitude: position.latitude, longitude: position.longitude);
  }

  @override
  Stream<GeoPoint> positionStream() => Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10, // metros: no se guarda cada temblor del GPS
        ),
      ).map((p) => (latitude: p.latitude, longitude: p.longitude));
}

/// GPS del celular con el permiso pedido en tiempo de ejecución.
///
/// Nunca cierra la app: si la plataforma no lo soporta o el plugin falla
/// (MissingPluginException, PlatformException u otro), responde
/// [LocationAccess.unsupported] o null y la pantalla sigue como antes.
class LocationService {
  /// Se reemplaza en las pruebas por un backend falso.
  static LocationBackend backend = const GeolocatorBackend();

  const LocationService._();

  /// Pide lo necesario para usar el GPS, explicando antes para qué
  /// ([purpose], por ejemplo "que el cliente vea por dónde vas"):
  /// - GPS apagado → ofrece abrir los ajustes de ubicación.
  /// - Permiso no dado → diálogo propio y luego el permiso del sistema.
  /// - "No volver a preguntar" → ofrece abrir los ajustes de la app.
  /// - Ubicación aproximada → avisa que se necesita la precisa.
  static Future<LocationAccess> ensurePermission(BuildContext context, {required String purpose}) async {
    if (!backend.isSupportedPlatform) return LocationAccess.unsupported;
    try {
      if (!await backend.isServiceEnabled()) {
        if (!context.mounted) return LocationAccess.serviceDisabled;
        final open = await _ask(
          context,
          icon: Icons.location_off_outlined,
          title: 'Activa la ubicación',
          text: 'El GPS de tu celular está apagado. Actívalo para $purpose.',
          accept: 'Abrir ajustes',
        );
        if (open) await backend.openLocationSettings();
        return LocationAccess.serviceDisabled;
      }

      var permission = await backend.checkPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.unableToDetermine) {
        if (!context.mounted) return LocationAccess.denied;
        final accepted = await _ask(
          context,
          icon: Icons.my_location,
          title: 'Permiso de ubicación',
          text: 'QuillaExpress usa tu ubicación solo mientras la app está abierta, para $purpose. '
              'A continuación tu celular te pedirá el permiso.',
          accept: 'Continuar',
        );
        if (!accepted) return LocationAccess.denied;
        permission = await backend.requestPermission();
        if (permission == LocationPermission.denied || permission == LocationPermission.unableToDetermine) {
          return LocationAccess.denied;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (!context.mounted) return LocationAccess.deniedForever;
        final open = await _ask(
          context,
          icon: Icons.settings_outlined,
          title: 'Permiso de ubicación bloqueado',
          text: 'Antes elegiste no permitir la ubicación. Para $purpose, actívala en los ajustes '
              'de la app (Permisos → Ubicación).',
          accept: 'Abrir ajustes',
        );
        if (open) await backend.openAppSettings();
        return LocationAccess.deniedForever;
      }

      if (await _isReduced()) {
        if (!context.mounted) return LocationAccess.reduced;
        final open = await _ask(
          context,
          icon: Icons.gps_not_fixed,
          title: 'Se necesita la ubicación precisa',
          text: 'Diste solo la ubicación aproximada, que puede fallar por varias cuadras. Para $purpose, '
              'activa "Usar ubicación precisa" en los ajustes de la app.',
          accept: 'Abrir ajustes',
        );
        if (open) await backend.openAppSettings();
        return LocationAccess.reduced;
      }
      return LocationAccess.granted;
    } catch (error) {
      // MissingPluginException, PlatformException o un fallo del sistema:
      // la app sigue como antes.
      debugPrint('LocationService.ensurePermission: $error');
      return LocationAccess.unsupported;
    }
  }

  /// true si ya hay permiso de ubicación precisa (no pregunta nada).
  static Future<bool> hasPermission() async {
    if (!backend.isSupportedPlatform) return false;
    try {
      final permission = await backend.checkPermission();
      if (permission != LocationPermission.whileInUse && permission != LocationPermission.always) return false;
      return await backend.isServiceEnabled() && !await _isReduced();
    } catch (error) {
      debugPrint('LocationService.hasPermission: $error');
      return false;
    }
  }

  /// Posición actual del GPS, o null si no se pudo (sin soporte, sin señal
  /// en 20 s o error del plugin). Pedir antes el permiso con [ensurePermission].
  static Future<GeoPoint?> currentPosition() async {
    if (!backend.isSupportedPlatform) return null;
    try {
      return await backend.currentPosition();
    } catch (error) {
      debugPrint('LocationService.currentPosition: $error');
      return null;
    }
  }

  /// Posiciones del GPS mientras alguien escuche (precisión alta, cada 10 m).
  /// null si la plataforma no tiene GPS o el plugin falla al empezar. Los
  /// errores posteriores llegan por el stream (hay que manejar onError).
  /// Solo en primer plano: no se pide ubicación en segundo plano.
  static Stream<GeoPoint>? positionStream() {
    if (!backend.isSupportedPlatform) return null;
    try {
      return backend.positionStream();
    } catch (error) {
      debugPrint('LocationService.positionStream: $error');
      return null;
    }
  }

  /// Algunas plataformas no informan la precisión: se toma como precisa.
  static Future<bool> _isReduced() async {
    try {
      return await backend.accuracy() == LocationAccuracyStatus.reduced;
    } catch (_) {
      return false;
    }
  }

  /// Mensaje para mostrar cuando no se pudo usar la ubicación, o null si no
  /// hace falta decir nada (concedido, o plataforma sin GPS).
  static String? message(LocationAccess access) => switch (access) {
        LocationAccess.granted || LocationAccess.unsupported => null,
        LocationAccess.serviceDisabled => 'El GPS está apagado.',
        LocationAccess.denied => 'No diste permiso de ubicación.',
        LocationAccess.deniedForever => 'El permiso de ubicación está bloqueado en los ajustes.',
        LocationAccess.reduced => 'Solo diste la ubicación aproximada.',
      };

  static Future<bool> _ask(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String text,
    required String accept,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(icon),
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Ahora no')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(accept)),
        ],
      ),
    );
    return result == true;
  }
}
