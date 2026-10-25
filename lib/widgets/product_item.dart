// lib/widgets/product_item.dart

import 'package:flutter/material.dart';
import '../models/product.dart';
import '../core/theme/app_theme.dart';
import 'app_image.dart';

class ProductItem extends StatelessWidget {
  final Product product;
  final double width;
  final VoidCallback? onTap;

  const ProductItem({super.key, required this.product, this.width = 100, this.onTap});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final imageHeight = width * 0.8;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AppImage(path: product.imageUrl, width: width, height: imageHeight),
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
                color: AppColors.secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
