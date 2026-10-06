// lib/models/product.dart

class Product {
  final String id;
  final String name;
  final String description;
  final double price;

  /// Ruta del asset. Es null si el producto aún no tiene foto
  /// (se muestra un ícono de relleno).
  final String? imageUrl;

  const Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    this.imageUrl,
  });
}
