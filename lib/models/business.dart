// lib/models/business.dart

import 'product.dart';

class Business {
  final String id;
  final String name;
  final String category;
  final String logoUrl;
  final List<Product> products;

  const Business({
    required this.id,
    required this.name,
    required this.category,
    required this.logoUrl,
    required this.products,
  });
}