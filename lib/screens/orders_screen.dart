// lib/screens/orders_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../data/mock_data.dart';
import '../models/order.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';

/// Pedidos del usuario con sesión (los confirmados en el checkout)
/// y, debajo, los pedidos de ejemplo.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final userOrders = session.currentUserOrders;

    return Scaffold(
      appBar: AppBar(title: const Text('Mis Pedidos')),
      body: ResponsiveCenter(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            if (userOrders.isNotEmpty) ...[
              const _SectionTitle('Tus pedidos'),
              for (final order in userOrders) _OrderCard(order: order),
            ] else if (!session.isLoggedIn)
              const _SectionNote('Inicia sesión para ver los pedidos que hagas.'),
            const _SectionTitle('Pedidos de ejemplo'),
            for (final order in MockData.orders) _OrderCard(order: order),
          ],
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
                _StatusLabel(status: order.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(order.businessName, style: theme.textTheme.bodyLarge),
            Text(
              order.date,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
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
                  color: AppColors.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  final OrderStatus status;

  const _StatusLabel({required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (status) {
      OrderStatus.enPreparacion => theme.colorScheme.tertiary,
      OrderStatus.enCamino => AppColors.secondary,
      OrderStatus.entregado => AppColors.primary,
      OrderStatus.cancelado => theme.colorScheme.error,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: theme.textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.bold),
      ),
    );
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
