// lib/widgets/popular_products.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/business.dart';
import '../models/product.dart';
import '../screens/product_detail_screen.dart';
import 'app_image.dart';

/// Un producto de "Lo más pedido": [units] vendidas (0 si se agregó para
/// completar la fila).
typedef PopularProduct = ({Product product, Business business, int units});

/// "Lo más pedido": fila deslizable de productos, del más vendido al menos.
class PopularProducts extends StatelessWidget {
  final List<PopularProduct> items;

  const PopularProducts({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, item) in items.indexed)
            Container(
              width: 140,
              margin: const EdgeInsets.only(right: 10),
              child: Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProductDetailScreen(product: item.product, business: item.business),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        children: [
                          AppImage(path: item.product.imageUrl, width: 140, height: 100),
                          // Puesto en el ranking (solo los que tienen ventas).
                          if (item.units > 0)
                            Positioned(
                              left: 6,
                              top: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.secondaryButton,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '#${index + 1}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: AppColors.textLight,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              'S/ ${item.product.price.toStringAsFixed(2)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.secondaryText,
                              ),
                            ),
                            Text(
                              item.units > 0
                                  ? '${item.units} ${item.units == 1 ? 'vendido' : 'vendidos'}'
                                  : item.business.category,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
