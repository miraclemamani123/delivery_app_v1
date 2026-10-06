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

/// Un pedido. Los de ejemplo vienen de mock_data.dart; los nuevos se crean
/// al confirmar el pago. Nunca guarda datos de tarjeta.
class Order {
  final String id;
  final String businessName;
  final String date; // dd/mm/aaaa
  final List<String> items; // ej. "2 x Chicharrón de Cerdo"
  final double total;
  final OrderStatus status;

  // Datos del checkout (los pedidos de ejemplo no los tienen).
  final PaymentMethod? paymentMethod;
  final String? address;
  final String? estimatedTime; // ej. "30-40 min"
  final double? changeDue; // vuelto, solo para pagos en efectivo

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
    this.changeDue,
  });
}
