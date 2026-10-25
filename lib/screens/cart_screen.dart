// lib/screens/cart_screen.dart

import 'package:flutter/material.dart';
import '../core/constants/app_limits.dart';
import '../core/theme/app_theme.dart';
import '../models/cart.dart';
import '../models/cart_item.dart';
import '../models/session.dart';
import '../widgets/app_image.dart';
import '../widgets/cart_scope.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';
import 'checkout_screen.dart';
import 'login_screen.dart';

/// Carrito: productos agregados, cantidades (+/-), eliminar y total en S/.
class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  /// Guardia de pago: sin sesión, primero abre el login. Si el usuario
  /// inicia sesión (o se registra), sigue directo al checkout. El carrito
  /// no se toca en ningún momento.
  /// Solo los clientes compran: con una cuenta de negocio, repartidor o admin
  /// se avisa y se vuelve a su inicio (su panel); el carrito queda para
  /// cuando entre un cliente.
  Future<void> _continueToPayment(BuildContext context) async {
    final session = SessionScope.read(context);
    if (!session.isLoggedIn) {
      final loggedIn = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginScreen(
            message: 'Inicia sesión para continuar con tu pedido',
            clientOnlyRegistration: true,
          ),
        ),
      );
      if (loggedIn != true || !context.mounted) return;
    }
    final notAllowed = Session.cannotBuyReason(session.currentUser!);
    if (notAllowed != null) {
      // Reemplaza el saludo del login: este aviso es más importante.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(notAllowed)));
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CheckoutScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.of(context);
    final partners = PartnerScope.of(context);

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
                        if (cart.isOrderFull) const _OrderLimitNotice(),
                        for (final item in cart.items)
                          _CartItemTile(
                            item: item,
                            cart: cart,
                            available: partners.isBusinessAvailable(item.business.id),
                          ),
                      ],
                    ),
                  ),
                  _CartSummary(
                    cart: cart,
                    // Si hay productos de un negocio suspendido, no se puede pagar.
                    canContinue: cart.items.every((item) => partners.isBusinessAvailable(item.business.id)),
                    onContinue: () => _continueToPayment(context),
                  ),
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

  /// false si el negocio fue suspendido después de agregar el producto.
  final bool available;

  const _CartItemTile({required this.item, required this.cart, required this.available});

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
                  if (!available)
                    Text(
                      'Negocio no disponible por ahora. Quita este producto para pagar.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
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
                            // Deshabilitado al llegar al tope del producto o del pedido.
                            onPressed: cart.canIncrement(product) ? () => cart.increment(product.id) : null,
                            icon: const Icon(Icons.add, size: 18),
                          ),
                        ],
                      ),
                      Text(
                        'S/ ${item.subtotal.toStringAsFixed(2)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppColors.secondaryText,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  if (item.quantity >= product.maxPerOrder)
                    Text(
                      'Máximo ${product.maxPerOrder} por pedido',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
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
  final bool canContinue;
  final VoidCallback onContinue;

  const _CartSummary({required this.cart, required this.canContinue, required this.onContinue});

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
              _OrderCounter(cart: cart),
              const SizedBox(height: 8),
              _SummaryRow(label: 'Subtotal', value: cart.subtotal),
              _SummaryRow(label: 'Envío', value: cart.deliveryFee),
              const Divider(),
              _SummaryRow(
                label: 'Total',
                value: cart.total,
                style: theme.textTheme.titleLarge,
              ),
              if (!canContinue) ...[
                const SizedBox(height: 8),
                Text(
                  'Quita los productos de negocios no disponibles para continuar.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: canContinue ? onContinue : null,
                style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                child: const Text('Continuar con el pago'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aviso al llegar al tope del pedido, con la opción de "Pedido especial"
/// (simulado). Va al inicio de la lista para no achicarla en celulares.
class _OrderLimitNotice extends StatelessWidget {
  const _OrderLimitNotice();

  void _showSpecialOrderDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.local_shipping_outlined, color: AppColors.primary, size: 48),
        title: const Text('Pedido especial'),
        content: const Text(
          'Para pedidos grandes, el negocio se comunicará contigo para '
          'coordinar la cantidad, el vehículo y el horario de entrega.\n\n'
          'Esta es una simulación: no se envió ninguna solicitud.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      color: AppColors.secondary.withValues(alpha: 0.1),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, color: AppColors.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Máximo ${AppLimits.maxPerOrder} productos por pedido para garantizar una entrega segura.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => _showSpecialOrderDialog(context),
                icon: const Icon(Icons.local_shipping_outlined),
                label: const Text('Pedido especial'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Contador "X/10 productos" con barra de progreso.
class _OrderCounter extends StatelessWidget {
  final Cart cart;

  const _OrderCounter({required this.cart});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = cart.isOrderFull ? AppColors.secondaryText : AppColors.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.shopping_bag_outlined, size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${cart.totalQuantity}/${AppLimits.maxPerOrder} productos',
                style: theme.textTheme.titleSmall?.copyWith(color: color, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: cart.totalQuantity / AppLimits.maxPerOrder,
          color: color,
          backgroundColor: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(4),
        ),
      ],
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
