// lib/screens/checkout_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/cart.dart';
import '../widgets/cart_scope.dart';
import '../widgets/responsive_center.dart';

/// Checkout: dirección de entrega, resumen del pedido y método de pago.
/// Solo se llega aquí con sesión iniciada (ver CartScreen).
class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Pago')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ResponsiveCenter(
          maxWidth: 720,
          child: _OrderSummary(cart: cart),
        ),
      ),
    );
  }
}

class _OrderSummary extends StatelessWidget {
  final Cart cart;

  const _OrderSummary({required this.cart});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Resumen del pedido', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final item in cart.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text('${item.quantity} x ${item.product.name}', style: theme.textTheme.bodyMedium),
                    ),
                    Text('S/ ${item.subtotal.toStringAsFixed(2)}', style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            const Divider(height: 20),
            _AmountRow(label: 'Subtotal', value: cart.subtotal),
            _AmountRow(label: 'Envío', value: cart.deliveryFee),
            _AmountRow(
              label: 'Total',
              value: cart.total,
              style: theme.textTheme.titleLarge?.copyWith(color: AppColors.secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  final String label;
  final double value;
  final TextStyle? style;

  const _AmountRow({required this.label, required this.value, this.style});

  @override
  Widget build(BuildContext context) {
    final textStyle = style ?? Theme.of(context).textTheme.bodyLarge;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: textStyle)),
          Text('S/ ${value.toStringAsFixed(2)}', style: textStyle),
        ],
      ),
    );
  }
}
