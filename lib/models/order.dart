// lib/models/order.dart

import 'geo_point.dart';

/// Estados del pedido:
/// en preparación → listo para recoger (el negocio; se asigna repartidor)
/// → en camino (el repartidor lo recogió) → entregado (el repartidor).
/// El negocio puede cancelar solo antes de que lo recojan.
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

  // Para los paneles del negocio y del repartidor.
  final String? customerName;
  final String? courierName; // null mientras no tiene repartidor
  final String? businessAddress; // dónde recoge el repartidor

  // Para el mapa: dónde recoger y dónde entregar (null en pedidos antiguos).
  final GeoPoint? businessLocation;
  final GeoPoint? deliveryLocation;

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
    this.customerName,
    this.courierName,
    this.businessAddress,
    this.businessLocation,
    this.deliveryLocation,
    this.history = const [],
  });
}
