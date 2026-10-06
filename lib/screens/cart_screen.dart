// lib/screens/cart_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/cart.dart';
import '../models/cart_item.dart';
import '../widgets/app_image.dart';
import '../widgets/cart_scope.dart';
import '../widgets/responsive_center.dart';

/// Carrito: productos agregados, cantidades (+/-), eliminar y total en S/.
class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  void _confirmOrder(BuildContext context, Cart cart) {
    final total = cart.total;

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.check_circle_outline, color: AppColors.primary, size: 48),
        title: const Text('¡Pedido confirmado!'),
        content: Text(
          'Total: S/ ${total.toStringAsFixed(2)}\n\n'
          'Este es un pedido de demostración: no se realizó ningún cobro '
          'ni se envió a ningún negocio.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              cart.clear();
              Navigator.of(dialogContext).pop();
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Mi Carrito')),
      body: cart.isEmpty
          ? const _EmptyCart()
          : ResponsiveCenter(
              maxWidth: 720,
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      children: [
                        for (final item in cart.items) _CartItemTile(item: item, cart: cart),
                      ],
                    ),
                  ),
                  _CartSummary(cart: cart, onConfirm: () => _confirmOrder(context, cart)),
                ],
              ),
            ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_cart_outlined, size: 72, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text('Tu carrito está vacío', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Agrega productos desde los negocios de Quillabamba.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
              icon: const Icon(Icons.storefront),
              label: const Text('Ver negocios'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  final CartItem item;
  final Cart cart;

  const _CartItemTile({required this.item, required this.cart});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final product = item.product;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppImage(path: product.imageUrl, width: 64, height: 64),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    item.business.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'S/ ${product.price.toStringAsFixed(2)} c/u',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  // Wrap: si no hay espacio, el subtotal baja a otra línea.
                  Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton.outlined(
                            tooltip: 'Quitar uno',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => cart.decrement(product.id),
                            icon: const Icon(Icons.remove, size: 18),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text('${item.quantity}', style: theme.textTheme.titleMedium),
                          ),
                          IconButton.outlined(
                            tooltip: 'Agregar uno',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => cart.increment(product.id),
                            icon: const Icon(Icons.add, size: 18),
                          ),
                        ],
                      ),
                      Text(
                        'S/ ${item.subtotal.toStringAsFixed(2)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Eliminar',
              onPressed: () => cart.remove(product.id),
              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartSummary extends StatelessWidget {
  final Cart cart;
  final VoidCallback onConfirm;

  const _CartSummary({required this.cart, required this.onConfirm});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SummaryRow(label: 'Subtotal', value: cart.subtotal),
              _SummaryRow(label: 'Envío', value: cart.deliveryFee),
              const Divider(),
              _SummaryRow(
                label: 'Total',
                value: cart.total,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: onConfirm,
                style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                child: const Text('Confirmar pedido'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final double value;
  final TextStyle? style;

  const _SummaryRow({required this.label, required this.value, this.style});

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
