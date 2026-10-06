// lib/widgets/product_item.dart

import 'package:flutter/material.dart';
import '../models/product.dart';
import '../core/theme/app_theme.dart';

class ProductItem extends StatelessWidget {
  final Product product;
  final double width;

  const ProductItem({super.key, required this.product, this.width = 100});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final imageHeight = width * 0.8;

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              product.imageUrl,
              width: width,
              height: imageHeight,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  width: width,
                  height: imageHeight,
                  color: AppColors.primary.withValues(alpha: 0.1),
                  child: const Icon(Icons.fastfood, color: AppColors.primary),
                );
              },
            ),
          ),
          const SizedBox(height: 4),
          Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500),
          ),
          Text(
            'S/ ${product.price.toStringAsFixed(2)}',
            style: textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}
