// lib/models/geo_point.dart

import 'dart:math' as math;

/// Un punto en el mapa (grados decimales).
typedef GeoPoint = ({double latitude, double longitude});

/// Cálculos simples con puntos del mapa. Las ubicaciones de la app son de
/// ejemplo y aproximadas (centro de Quillabamba).
class GeoPoints {
  /// Plaza de Armas de Quillabamba (aproximada). Se usa cuando un negocio
  /// todavía no tiene ubicación.
  static const GeoPoint quillabamba = (latitude: -12.8636, longitude: -72.6927);

  /// Distancia en metros en línea recta (fórmula de haversine).
  static double distanceMeters(GeoPoint a, GeoPoint b) {
    const earthRadius = 6371000.0;
    double rad(double degrees) => degrees * math.pi / 180;
    final dLat = rad(b.latitude - a.latitude);
    final dLng = rad(b.longitude - a.longitude);
    final h = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * earthRadius * math.asin(math.sqrt(h));
  }

  /// Punto a una fracción [t] (0 a 1) del camino recto de [a] a [b].
  static GeoPoint lerp(GeoPoint a, GeoPoint b, double t) {
    final f = t.clamp(0.0, 1.0);
    return (
      latitude: a.latitude + (b.latitude - a.latitude) * f,
      longitude: a.longitude + (b.longitude - a.longitude) * f,
    );
  }
}
