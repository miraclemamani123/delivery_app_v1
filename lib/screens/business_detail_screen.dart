// lib/screens/business_detail_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/business.dart';
import '../widgets/app_image.dart';
import '../widgets/cart_icon_button.dart';
import '../widgets/product_item.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';
import 'product_detail_screen.dart';

/// Detalle de un negocio: encabezado con sus datos y todos sus productos.
class BusinessDetailScreen extends StatelessWidget {
  final Business business;

  const BusinessDetailScreen({super.key, required this.business});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(business.name),
        actions: [
          _FavoriteButton(businessId: business.id),
          const CartIconButton(),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ResponsiveCenter(
          maxWidth: 1000,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BusinessHeader(business: business),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  'Productos (${business.products.length})',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: business.products.isEmpty
                    ? Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Icon(Icons.inventory_2_outlined, color: theme.colorScheme.onSurfaceVariant),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Pronto agregará sus productos',
                                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _ProductsGrid(business: business),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusinessHeader extends StatelessWidget {
  final Business business;

  const _BusinessHeader({required this.business});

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
                AppImage(
                  path: business.logoUrl,
                  width: 72,
                  height: 72,
                  borderRadius: 12,
                  fallbackIcon: Icons.storefront,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(business.name, style: theme.textTheme.titleLarge),
                      Text(
                        business.category,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(business.description, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _InfoTag(
                  icon: Icons.star,
                  iconColor: AppColors.secondary,
                  text: business.ratingLabel,
                ),
                _InfoTag(icon: Icons.schedule, text: business.deliveryTime),
                _InfoTag(
                  icon: Icons.delivery_dining,
                  text: 'Envío S/ ${business.deliveryFee.toStringAsFixed(2)}',
                ),
                _InfoTag(icon: Icons.place_outlined, text: business.address),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoTag extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color iconColor;

  const _InfoTag({
    required this.icon,
    required this.text,
    this.iconColor = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
      ],
    );
  }
}

/// Grilla responsive: calcula cuántas columnas caben según el ancho.
/// Usa Wrap (no GridView) para que cada tarjeta tome la altura de su texto
/// y no haya overflow con letra grande.
class _ProductsGrid extends StatelessWidget {
  final Business business;

  const _ProductsGrid({required this.business});

  static const double _spacing = 12;
  static const double _minTileWidth = 150;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / (_minTileWidth + _spacing)).floor().clamp(2, 6);
        final tileWidth = (constraints.maxWidth - _spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: _spacing,
          runSpacing: 16,
          children: [
            for (final product in business.products)
              ProductItem(
                product: product,
                width: tileWidth,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProductDetailScreen(product: product, business: business),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Corazón para guardar el negocio en Favoritos (solo con sesión iniciada).
class _FavoriteButton extends StatelessWidget {
  final String businessId;

  const _FavoriteButton({required this.businessId});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    if (!session.isLoggedIn) return const SizedBox.shrink();
    final isFavorite = session.isFavorite(businessId);

    return IconButton(
      tooltip: isFavorite ? 'Quitar de favoritos' : 'Agregar a favoritos',
      icon: Icon(isFavorite ? Icons.favorite : Icons.favorite_border),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        final error = await session.toggleFavorite(businessId);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(
          content: Text(error ?? (isFavorite ? 'Quitado de favoritos' : 'Agregado a favoritos')),
        ));
      },
    );
  }
}
