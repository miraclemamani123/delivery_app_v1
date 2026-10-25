// lib/models/delivery_simulation.dart

import 'geo_point.dart';
import 'order.dart';

/// Posición del repartidor en camino, SIMULADA: no hay GPS ni servidor.
/// Desde que lo recoge (hora de "en camino" en el historial), avanza en línea
/// recta del negocio al punto de entrega a velocidad de moto en ciudad.
/// En una app real la posición llegaría del GPS del repartidor por un servidor.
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
}
