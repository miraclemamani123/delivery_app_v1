// lib/screens/product_detail_screen.dart

import 'package:flutter/material.dart';
import '../core/constants/app_limits.dart';
import '../core/theme/app_theme.dart';
import '../models/business.dart';
import '../models/cart.dart';
import '../models/product.dart';
import '../widgets/app_image.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/cart_scope.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import 'cart_screen.dart';

/// Detalle de un producto: foto grande, descripción, precio y botón "Agregar".
class ProductDetailScreen extends StatefulWidget {
  final Product product;
  final Business business;

  const ProductDetailScreen({super.key, required this.product, required this.business});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  // En pantallas de al menos este ancho, foto e información van lado a lado.
  static const double _wideBreakpoint = 700;

  int _quantity = 1;

  void _addToCart() {
    final result = CartScope.read(context).add(widget.product, widget.business, quantity: _quantity);

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(_resultMessage(result)),
        action: SnackBarAction(
          label: 'Ver carrito',
          onPressed: () {
            // El usuario pudo haber salido de esta pantalla antes de tocar.
            if (!mounted) return;
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CartScreen()),
            );
          },
        ),
      ),
    );
    setState(() => _quantity = 1);
  }

  /// Texto del SnackBar según si se agregó todo o se llegó a un tope.
  String _resultMessage(CartAddResult result) {
    final product = widget.product;
    final added = result.addedQuantity;

    switch (result.status) {
      case CartAddStatus.added:
        return 'Agregado al carrito: $added x ${product.name}';
      case CartAddStatus.productLimitReached:
        final limit = 'Máximo ${product.maxPerOrder} de ${product.name} por pedido.';
        return added > 0
            ? 'Solo se agregaron $added: $limit'
            : 'Ya tienes el máximo en tu carrito. $limit';
      case CartAddStatus.orderLimitReached:
        const limit = 'Máximo ${AppLimits.maxPerOrder} productos por pedido.';
        return added > 0
            ? 'Solo se agregaron $added: $limit'
            : 'Tu pedido ya está completo. $limit';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product.name),
        actions: const [CartIconButton()],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 1000,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= _wideBreakpoint;

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppImage(
                        path: widget.product.imageUrl,
                        width: double.infinity,
                        height: 380,
                        borderRadius: 16,
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(child: _buildInfo(context)),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppImage(
                    path: widget.product.imageUrl,
                    width: double.infinity,
                    height: 260,
                    borderRadius: 16,
                  ),
                  const SizedBox(height: 16),
                  _buildInfo(context),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildInfo(BuildContext context) {
    final theme = Theme.of(context);
    final product = widget.product;
    final isAvailable = PartnerScope.of(context).isBusinessAvailable(widget.business.id);
    final total = product.price * _quantity;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(product.name, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.storefront, size: 18, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                widget.business.name,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'S/ ${product.price.toStringAsFixed(2)}',
          style: theme.textTheme.headlineSmall?.copyWith(
            color: AppColors.secondaryText,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),
        Text('Descripción', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(product.description, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 24),
        Row(
          children: [
            Text('Cantidad', style: theme.textTheme.titleMedium),
            const Spacer(),
            IconButton.outlined(
              tooltip: 'Quitar uno',
              onPressed: _quantity > 1 ? () => setState(() => _quantity--) : null,
              icon: const Icon(Icons.remove),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('$_quantity', style: theme.textTheme.titleLarge),
            ),
            IconButton.outlined(
              tooltip: 'Agregar uno',
              // El selector no pasa del máximo del producto.
              onPressed: _quantity < product.maxPerOrder ? () => setState(() => _quantity++) : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        Text(
          'Máximo ${product.maxPerOrder} por pedido',
          textAlign: TextAlign.end,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        if (!isAvailable) ...[
          Text(
            'Este negocio no está disponible por ahora.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
          const SizedBox(height: 8),
        ],
        ElevatedButton.icon(
          // Si el negocio fue suspendido mientras se veía, no se puede agregar.
          onPressed: isAvailable ? _addToCart : null,
          style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
          icon: const Icon(Icons.add_shopping_cart),
          label: Text('Agregar · S/ ${total.toStringAsFixed(2)}'),
        ),
      ],
    );
  }
}
