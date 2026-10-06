// lib/models/order.dart

enum OrderStatus {
  enCamino('En camino'),
  entregado('Entregado'),
  cancelado('Cancelado');

  final String label;

  const OrderStatus(this.label);
}

/// Pedido de ejemplo para la pantalla "Mis Pedidos" (solo mock data).
class Order {
  final String id;
  final String businessName;
  final String date; // dd/mm/aaaa
  final List<String> items; // ej. "2 x Chicharrón de Cerdo"
  final double total;
  final OrderStatus status;

  const Order({
    required this.id,
    required this.businessName,
    required this.date,
    required this.items,
    required this.total,
    required this.status,
  });
}
