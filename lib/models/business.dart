// lib/models/business.dart

import 'product.dart';

class Business {
  final String id;
  final String name;
  final String category;
  final String description;
  final String address;
  final String deliveryTime; // ej. "25-35 min"
  final double rating; // de 1.0 a 5.0
  final double deliveryFee; // costo de envío en S/
  final String? logoUrl; // null: negocio nuevo sin logo (ícono de relleno)
  final List<Product> products;

  const Business({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.address,
    required this.deliveryTime,
    required this.rating,
    required this.deliveryFee,
    this.logoUrl,
    required this.products,
  });

  /// "4.7", o "Nuevo" si todavía no tiene calificaciones.
  String get ratingLabel => rating > 0 ? rating.toStringAsFixed(1) : 'Nuevo';
}
