// lib/models/order.dart

enum OrderStatus {
  enPreparacion('En preparación'),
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
  });
}
