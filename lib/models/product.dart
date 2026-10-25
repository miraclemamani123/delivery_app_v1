// lib/models/product.dart

import '../core/constants/app_limits.dart';

/// Datos del formulario de un producto (panel del negocio).
typedef ProductDraft = ({String name, String description, double price, int maxPerOrder});

class Product {
  final String id;
  final String name;
  final String description;
  final double price;

  /// Ruta del asset. Es null si el producto aún no tiene foto
  /// (se muestra un ícono de relleno).
  final String? imageUrl;

  /// Máximo de unidades de este producto en un pedido.
  final int maxPerOrder;

  const Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    this.imageUrl,
    this.maxPerOrder = AppLimits.defaultMaxPerProduct,
  });
}
