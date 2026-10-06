// lib/widgets/app_image.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// Imagen de assets/images/ con esquinas redondeadas.
/// Si la ruta es null o el archivo no existe, muestra un ícono de relleno.
class AppImage extends StatelessWidget {
  final String? path;
  final double? width;
  final double? height;
  final IconData fallbackIcon;
  final double borderRadius;

  const AppImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fallbackIcon = Icons.fastfood,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    final imagePath = path;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: imagePath == null
          ? _placeholder()
          : Image.asset(
              imagePath,
              width: width,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => _placeholder(),
            ),
    );
  }

  Widget _placeholder() {
    final iconSize = height == null ? 32.0 : (height! * 0.4).clamp(20.0, 72.0);
    return Container(
      width: width,
      height: height,
      color: AppColors.primary.withValues(alpha: 0.1),
      child: Icon(fallbackIcon, color: AppColors.primary, size: iconSize),
    );
  }
}
