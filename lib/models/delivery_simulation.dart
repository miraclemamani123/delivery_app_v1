// lib/models/delivery_simulation.dart

import '../core/constants/app_limits.dart';
import 'geo_point.dart';
import 'order.dart';

/// Dónde mostrar al repartidor en el mapa: posición, avance (0 a 1), tiempo
/// que falta y si es la posición real del GPS ([isReal]) o la estimada.
typedef CourierPosition = ({GeoPoint position, double progress, Duration remaining, bool isReal});

/// Posición del repartidor en camino.
/// - Real: la última del GPS del repartidor guardada en el pedido (Fase 6),
///   si es reciente (AppLimits.realPositionMaxAgeMinutes).
/// - Estimada (SIMULADA): desde que lo recoge (hora de "en camino" en el
///   historial), avanza en línea recta del negocio al punto de entrega a
///   velocidad de moto en ciudad. Se usa sin GPS, sin permiso o si la última
///   posición real es antigua.
class DeliverySimulation {
  /// 15 km/h, en metros por segundo.
  static const double speedMetersPerSecond = 15 * 1000 / 3600;

  /// Aunque esté muy cerca, el viaje dura al menos esto.
  static const Duration minimumTrip = Duration(minutes: 2);

  static Duration tripDuration(GeoPoint from, GeoPoint to) {
    final seconds = GeoPoints.distanceMeters(from, to) / speedMetersPerSecond;
    final trip = Duration(seconds: seconds.round());
    return trip < minimumTrip ? minimumTrip : trip;
  }

  /// Dónde va el repartidor en [now]: posición, avance (0 a 1) y tiempo que
  /// falta. null si el pedido no está en camino o no tiene punto de entrega.
  static ({GeoPoint position, double progress, Duration remaining})? at(Order order, DateTime now) {
    final destination = order.deliveryLocation;
    final pickedUpAt = order.pickedUpAt;
    if (order.status != OrderStatus.enCamino || destination == null || pickedUpAt == null) return null;

    final origin = order.businessLocation ?? GeoPoints.quillabamba;
    final trip = tripDuration(origin, destination);
    final elapsed = now.difference(pickedUpAt);
    final progress = (elapsed.inMilliseconds / trip.inMilliseconds).clamp(0.0, 1.0);
    final remaining = progress >= 1 ? Duration.zero : trip - elapsed;
    return (position: GeoPoints.lerp(origin, destination, progress), progress: progress, remaining: remaining);
  }

  /// A menos de esto del punto de entrega, se considera que llegó.
  static const double arrivedMeters = 30;

  /// true si [order] tiene una posición real del GPS de hace como máximo
  /// AppLimits.realPositionMaxAgeMinutes en [now].
  static bool hasRecentRealPosition(Order order, DateTime now) {
    final at = order.courierLocationAt;
    if (order.courierLocation == null || at == null) return false;
    return now.difference(at) <= const Duration(minutes: AppLimits.realPositionMaxAgeMinutes);
  }

  /// Dónde mostrar al repartidor en [now]: la posición real si es reciente;
  /// si no, la simulada ([at]). null si no está en camino o no tiene punto
  /// de entrega.
  static CourierPosition? courierPosition(Order order, DateTime now) {
    final simulated = at(order, now);
    if (simulated == null) return null;
    if (!hasRecentRealPosition(order, now)) {
      return (
        position: simulated.position,
        progress: simulated.progress,
        remaining: simulated.remaining,
        isReal: false,
      );
    }

    // Con la posición real, el tiempo que falta se calcula desde donde está,
    // a la misma velocidad (línea recta).
    final real = order.courierLocation!;
    final destination = order.deliveryLocation!;
    final origin = order.businessLocation ?? GeoPoints.quillabamba;
    final left = GeoPoints.distanceMeters(real, destination);
    final total = GeoPoints.distanceMeters(origin, destination);
    final arrived = left <= arrivedMeters;
    return (
      position: real,
      progress: arrived ? 1.0 : total <= 0 ? 0.0 : (1 - left / total).clamp(0.0, 0.99),
      remaining: arrived ? Duration.zero : Duration(seconds: (left / speedMetersPerSecond).round()),
      isReal: true,
    );
  }
}
