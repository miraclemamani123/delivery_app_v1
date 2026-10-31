// lib/widgets/business_card.dart

import 'package:flutter/material.dart';
import '../models/business.dart';
import '../models/product.dart';
import '../screens/business_detail_screen.dart';
import '../screens/product_detail_screen.dart';
import '../core/theme/app_theme.dart';
import 'app_image.dart';
import 'product_item.dart';

class BusinessCard extends StatelessWidget {
  /// Productos principales que se muestran en la tarjeta.
  static const int maxVisibleProducts = 3;

  final Business business;

  /// Productos a mostrar en vez de los primeros (por ejemplo, los que
  /// coinciden con la búsqueda del Inicio).
  final List<Product>? highlightedProducts;

  const BusinessCard({super.key, required this.business, this.highlightedProducts});

  void _openBusiness(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BusinessDetailScreen(business: business)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mainProducts = (highlightedProducts ?? business.products).take(maxVisibleProducts).toList();
    final hiddenCount = business.products.length - mainProducts.length;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openBusiness(context),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Encabezado del negocio
              Row(
                children: [
                  AppImage(
                    path: business.logoUrl,
                    width: 48,
                    height: 48,
                    fallbackIcon: Icons.storefront,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          business.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          business.category,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Calificación, tiempo y costo de envío, como en las apps de delivery.
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _Badge(icon: Icons.star, text: business.ratingLabel, color: AppColors.secondaryText),
                  _Badge(icon: Icons.schedule, text: business.deliveryTime, color: AppColors.primary),
                  _Badge(
                    icon: Icons.delivery_dining,
                    text: business.deliveryFee == 0
                        ? 'Envío gratis'
                        : 'Envío S/ ${business.deliveryFee.toStringAsFixed(2)}',
                    color: AppColors.primary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Negocio aprobado pero sin productos todavía: no hay nada que pedir.
              if (business.products.isEmpty)
                Row(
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
                )
              else
                // Productos principales renderizados de golpe (scroll horizontal).
                // La altura se ajusta al contenido: no hay overflow con texto grande.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final product in mainProducts) ...[
                        ProductItem(
                          product: product,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ProductDetailScreen(product: product, business: business),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                    ],
                  ),
                ),
              if (hiddenCount > 0)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _openBusiness(context),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.chevron_right),
                    label: Text('Ver todos (${business.products.length})'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;

  const _Badge({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
