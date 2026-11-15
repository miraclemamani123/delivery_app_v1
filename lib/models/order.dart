// lib/models/order.dart

import '../core/constants/app_limits.dart';
import 'geo_point.dart';

/// Estados del pedido:
/// en preparación → listo para recoger (el negocio; se asigna repartidor, o
/// espera en cola si todos están ocupados) → en camino (el repartidor lo
/// recogió) → entregado (el repartidor).
/// El negocio puede cancelar solo antes de que lo recojan; el cliente, si
/// espera en cola más de AppLimits.maxQueueWaitMinutes minutos.
enum OrderStatus {
  enPreparacion('En preparación'),
  listo('Listo para recoger'),
  enCamino('En camino'),
  entregado('Entregado'),
  cancelado('Cancelado');

  final String label;

  const OrderStatus(this.label);
}

/// Métodos de pago simulados del checkout.
enum PaymentMethod {
  efectivo('Efectivo'),
  yapePlin('Yape / Plin'),
  tarjeta('Tarjeta');

  final String label;

  const PaymentMethod(this.label);
}

/// Un cambio de estado del pedido y su hora ('2026-10-03 12:15:00').
typedef OrderStatusChange = ({OrderStatus status, String changedAt});

/// Evidencia de entrega (tabla delivery_evidence): foto que tomó el
/// repartidor ([photoPath], ruta completa del archivo, o null si entregó sin
/// foto), dónde ([location], null sin GPS) y cuándo ([takenAt]).
typedef DeliveryEvidence = ({String? photoPath, GeoPoint? location, DateTime takenAt});

/// Un pedido, guardado en las tablas orders, order_items y payments.
/// Nunca guarda datos de tarjeta.
class Order {
  final String id;
  final String businessName;
  final String date; // dd/mm/aaaa
  final List<String> items; // ej. "2 x Chicharrón de Cerdo"
  final double total;
  final OrderStatus status;

  // Datos del checkout.
  final PaymentMethod? paymentMethod;
  final String? address;
  final String? estimatedTime; // ej. "30-40 min"
  final double? cashGiven; // "paga con", solo para pagos en efectivo
  final double? changeDue; // vuelto, solo para pagos en efectivo
  final double? refundAmount; // reembolso simulado si se canceló (Yape/Plin o tarjeta)

  // Para los paneles del negocio y del repartidor.
  final String? customerName;
  final String? courierName; // null mientras no tiene repartidor
  final String? businessAddress; // dónde recoge el repartidor

  // Para el mapa: dónde recoger y dónde entregar (null en pedidos antiguos).
  final GeoPoint? businessLocation;
  final GeoPoint? deliveryLocation;

  // Última posición real (GPS) del repartidor mientras lo lleva y su hora
  // (esquema v5). null si no tiene GPS, no dio permiso o el pedido es antiguo.
  final GeoPoint? courierLocation;
  final DateTime? courierLocationAt;

  /// Solo en pedidos entregados con foto o ubicación (esquema v5).
  final DeliveryEvidence? deliveryEvidence;

  /// Historial de estados, del más antiguo al más reciente (tabla
  /// order_status_history), para la línea de tiempo.
  final List<OrderStatusChange> history;

  /// Hora en que el repartidor lo recogió (pasó a "en camino"), del historial.
  DateTime? get pickedUpAt {
    for (final change in history) {
      if (change.status == OrderStatus.enCamino) return DateTime.parse(change.changedAt);
    }
    return null;
  }

  /// Hora en que el negocio lo marcó listo, del historial.
  DateTime? get readyAt {
    for (final change in history) {
      if (change.status == OrderStatus.listo) return DateTime.parse(change.changedAt);
    }
    return null;
  }

  /// Listo pero sin repartidor: espera en la cola al primero que se libere.
  bool get isWaitingForCourier => status == OrderStatus.listo && courierName == null;

  /// Minutos que lleva esperando repartidor (0 si no está en cola).
  int minutesWaiting(DateTime now) {
    final ready = readyAt;
    return isWaitingForCourier && ready != null ? now.difference(ready).inMinutes : 0;
  }

  /// Esperó demasiado: el negocio lo ve en rojo y el cliente puede cancelarlo
  /// con reembolso.
  bool waitedTooLong(DateTime now) => minutesWaiting(now) >= AppLimits.maxQueueWaitMinutes;

  /// Copia del pedido con otra posición real del repartidor (para mostrar
  /// la más nueva del GPS sin volver a leer la base).
  Order withCourierLocation(GeoPoint location, DateTime at) => Order(
        id: id,
        businessName: businessName,
        date: date,
        items: items,
        total: total,
        status: status,
        paymentMethod: paymentMethod,
        address: address,
        estimatedTime: estimatedTime,
        cashGiven: cashGiven,
        changeDue: changeDue,
        refundAmount: refundAmount,
        customerName: customerName,
        courierName: courierName,
        businessAddress: businessAddress,
        businessLocation: businessLocation,
        deliveryLocation: deliveryLocation,
        courierLocation: location,
        courierLocationAt: at,
        deliveryEvidence: deliveryEvidence,
        history: history,
      );

  const Order({
    required this.id,
    required this.businessName,
    required this.date,
    required this.items,
    required this.total,
    required this.status,
    this.paymentMethod,
    this.address,
    this.estimatedTime,
    this.cashGiven,
    this.changeDue,
    this.refundAmount,
    this.customerName,
    this.courierName,
    this.businessAddress,
    this.businessLocation,
    this.deliveryLocation,
    this.courierLocation,
    this.courierLocationAt,
    this.deliveryEvidence,
    this.history = const [],
  });
}

/// Cuántos pedidos más se pueden repartir ahora; se revisa antes de pagar.
/// Lugares = repartidores disponibles × pedidos que lleva cada uno a la vez.
/// Pendientes = pedidos que todavía necesitan repartidor (en preparación o
/// listos en cola). Es una previsión: el repartidor se asigna al final.
class DeliveryCapacity {
  final int availableCouriers;
  final int pendingOrders;

  const DeliveryCapacity({required this.availableCouriers, required this.pendingOrders});

  int get slots => availableCouriers * AppLimits.maxActiveOrdersPerCourier;

  int get remaining => slots - pendingOrders;

  /// Motivo por el que no se puede pagar ahora, o null si se puede.
  String? get blockReason {
    if (availableCouriers == 0) return 'No hay repartidores disponibles ahora. Intenta en unos minutos.';
    if (remaining <= 0) return 'Hay muchos pedidos en este momento. Intenta en unos minutos.';
    return null;
  }

  /// Se puede pagar, pero quedan pocos lugares: el pedido puede demorar más.
  bool get highDemand => blockReason == null && remaining <= AppLimits.highDemandSlots;
}
