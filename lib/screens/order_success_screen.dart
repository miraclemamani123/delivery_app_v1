// lib/screens/order_success_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/order.dart';
import '../widgets/responsive_center.dart';
import 'orders_screen.dart';

/// Pedido confirmado: número, resumen, tiempo estimado y botones finales.
class OrderSuccessScreen extends StatelessWidget {
  final Order order;

  const OrderSuccessScreen({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final changeDue = order.changeDue;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pedido confirmado'),
        automaticallyImplyLeading: false,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 560,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.check_circle, size: 72, color: AppColors.primary),
              const SizedBox(height: 8),
              Text('¡Gracias por tu pedido!', textAlign: TextAlign.center, style: textTheme.headlineSmall),
              Text(
                'Pedido ${order.id}',
                textAlign: TextAlign.center,
                style: textTheme.titleMedium?.copyWith(color: AppColors.secondaryText, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _InfoRow(
                        icon: Icons.schedule,
                        label: 'Tiempo estimado',
                        value: order.estimatedTime ?? '-',
                      ),
                      _InfoRow(icon: Icons.storefront, label: 'Negocio', value: order.businessName),
                      _InfoRow(icon: Icons.place_outlined, label: 'Entrega en', value: order.address ?? '-'),
                      _InfoRow(
                        icon: Icons.payments_outlined,
                        label: 'Pago',
                        value: order.paymentMethod?.label ?? '-',
                      ),
                      if (changeDue != null)
                        _InfoRow(
                          icon: Icons.savings_outlined,
                          label: 'Tu vuelto',
                          value: 'S/ ${changeDue.toStringAsFixed(2)}',
                        ),
                      const Divider(height: 24),
                      for (final item in order.items) Text(item, style: textTheme.bodyMedium),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: Text('Total', style: textTheme.titleLarge)),
                          Text(
                            'S/ ${order.total.toStringAsFixed(2)}',
                            style: textTheme.titleLarge?.copyWith(color: AppColors.secondaryText),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const OrdersScreen()),
                ),
                style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Ver mis pedidos'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.popUntil(context, (route) => route.isFirst),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                icon: const Icon(Icons.home_outlined),
                label: const Text('Volver al inicio'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                Text(value, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
