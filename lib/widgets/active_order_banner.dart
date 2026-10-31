// lib/widgets/active_order_banner.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/order.dart';
import '../screens/order_tracking_screen.dart';
import '../screens/orders_screen.dart';

/// Pedido en curso del cliente (en preparación, listo o en camino), arriba del
/// Inicio, con acceso directo a "Seguir mi pedido".
class ActiveOrderBanner extends StatelessWidget {
  /// Pedidos en curso, el más reciente primero.
  final List<Order> orders;

  const ActiveOrderBanner({super.key, required this.orders});

  static bool isActive(Order order) =>
      order.status == OrderStatus.enPreparacion ||
      order.status == OrderStatus.listo ||
      order.status == OrderStatus.enCamino;

  static String _description(Order order) {
    final courier = order.courierName ?? 'El repartidor';
    return switch (order.status) {
      OrderStatus.enPreparacion => '${order.businessName} está preparando tu pedido.',
      OrderStatus.listo when order.isWaitingForCourier => 'Está listo. Buscando repartidor…',
      OrderStatus.listo => '$courier va al negocio a recogerlo.',
      OrderStatus.enCamino => '$courier lo lleva a tu dirección.',
      OrderStatus.entregado || OrderStatus.cancelado => order.status.label,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = orders.first;
    final style = AppStatusColors.of(context).forOrder(order.status);
    final more = orders.length - 1;

    void open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

    return Card(
      color: style.background,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: style.color,
              child: Icon(style.icon, color: AppColors.textLight),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pedido ${order.id} · ${order.isWaitingForCourier ? 'Buscando repartidor' : order.status.label}',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: style.color),
                  ),
                  Text(_description(order), style: theme.textTheme.bodySmall),
                  if (more > 0)
                    Text(
                      more == 1 ? 'y 1 pedido más en curso' : 'y $more pedidos más en curso',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => open(
                order.deliveryLocation != null ? OrderTrackingScreen(orderId: order.id) : const OrdersScreen(),
              ),
              child: Text(order.deliveryLocation != null ? 'Seguir' : 'Ver'),
            ),
          ],
        ),
      ),
    );
  }
}
