// lib/screens/orders_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/order.dart';
import '../widgets/delivery_evidence_view.dart';
import '../widgets/order_timeline.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';
import 'order_tracking_screen.dart';

/// Pedidos del usuario con sesión, leídos de la base de datos (los de ejemplo
/// son del Usuario Demo).
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final userOrders = session.currentUserOrders;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis Pedidos'),
        actions: [
          if (session.isLoggedIn)
            IconButton(tooltip: 'Actualizar pedidos', icon: const Icon(Icons.refresh), onPressed: session.reloadOrders),
        ],
      ),
      body: ResponsiveCenter(
        maxWidth: 720,
        // Deslizar hacia abajo vuelve a leer los pedidos (por ejemplo, para
        // ver si ya le asignaron repartidor).
        child: RefreshIndicator(
          onRefresh: session.reloadOrders,
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              const _SectionTitle('Tus pedidos'),
              if (!session.isLoggedIn)
                const _SectionNote('Inicia sesión para ver tus pedidos.')
              else if (userOrders.isEmpty)
                const _SectionNote('Todavía no tienes pedidos.'),
              for (final order in userOrders) _OrderCard(order: order),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Order order;

  const _OrderCard({required this.order});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pedido ${order.id}',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                OrderStatusLabel(status: order.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(order.businessName, style: theme.textTheme.bodyLarge),
            Text(
              order.date,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            OrderTimeline(order: order),
            if (order.isWaitingForCourier) _WaitingNotice(order: order),
            if (order.status == OrderStatus.cancelado && order.paymentMethod != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _Detail(
                  icon: Icons.currency_exchange,
                  text: order.refundAmount != null
                      ? 'Reembolsado S/ ${order.refundAmount!.toStringAsFixed(2)} a tu '
                          '${order.paymentMethod!.label} (simulado).'
                      : 'No se te cobró nada (pago en efectivo).',
                ),
              ),
            const Divider(height: 20),
            for (final item in order.items) Text(item, style: theme.textTheme.bodyMedium),
            if (order.paymentMethod != null || order.estimatedTime != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  if (order.paymentMethod != null)
                    _Detail(icon: Icons.payments_outlined, text: order.paymentMethod!.label),
                  if (order.estimatedTime != null)
                    _Detail(icon: Icons.schedule, text: order.estimatedTime!),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Total: S/ ${order.total.toStringAsFixed(2)}',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.secondaryText,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            // Entregado: la foto, la hora y el lugar que registró el repartidor.
            if (order.status == OrderStatus.entregado && order.deliveryEvidence != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => DeliveryEvidenceView.show(context, order),
                  icon: Icon(
                    order.deliveryEvidence!.photoPath != null ? Icons.photo_camera_outlined : Icons.verified_outlined,
                  ),
                  label: const Text('Ver evidencia de entrega'),
                ),
              ),
            // Mientras el pedido está en curso, se puede seguir en el mapa.
            if (order.deliveryLocation != null &&
                (order.status == OrderStatus.enPreparacion ||
                    order.status == OrderStatus.listo ||
                    order.status == OrderStatus.enCamino))
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: order.id)),
                  ),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Seguir mi pedido'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Etiqueta con el color y el ícono del estado del pedido (también la usa el
/// panel del negocio).
class OrderStatusLabel extends StatelessWidget {
  final OrderStatus status;

  const OrderStatusLabel({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = AppStatusColors.of(context).forOrder(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 14, color: style.color),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: theme.textTheme.labelMedium?.copyWith(color: style.color, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

/// Pedido listo que espera repartidor en cola. Pasados
/// AppLimits.maxQueueWaitMinutes minutos, el cliente puede cancelarlo con
/// reembolso.
class _WaitingNotice extends StatelessWidget {
  final Order order;

  const _WaitingNotice({required this.order});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final tooLong = order.waitedTooLong(now);

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tooLong ? theme.colorScheme.errorContainer : AppColors.secondary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.hourglass_top, size: 20, color: tooLong ? theme.colorScheme.error : AppColors.secondaryText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tu pedido está listo y estamos buscando un repartidor: todos están ocupados '
                  '(esperando hace ${order.minutesWaiting(now)} min). Se asigna al primero que se libere.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          if (tooLong)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _cancel(context),
                style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                child: Text(
                  order.paymentMethod == PaymentMethod.efectivo ? 'Cancelar pedido' : 'Cancelar y recibir reembolso',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _cancel(BuildContext context) async {
    final cash = order.paymentMethod == PaymentMethod.efectivo;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Cancelar el pedido ${order.id}'),
        content: Text(
          cash
              ? 'Pagabas en efectivo, así que no se te cobró nada.'
              : 'Te devolveremos S/ ${order.total.toStringAsFixed(2)} a tu ${order.paymentMethod?.label ?? 'medio de pago'} (simulado).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Seguir esperando')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Sí, cancelar')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final error = await SessionScope.read(context).cancelWaitingOrder(order);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(error ?? (cash ? 'Pedido ${order.id} cancelado.' : 'Pedido ${order.id} cancelado. Reembolso en camino.')),
    ));
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _SectionNote extends StatelessWidget {
  final String text;

  const _SectionNote(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Detail({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
      ],
    );
  }
}
