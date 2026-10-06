// lib/models/cart_item.dart

import 'business.dart';
import 'product.dart';

/// Un producto dentro del carrito, con su cantidad.
class CartItem {
  final Product product;
  final Business business;
  int quantity;

  CartItem({
    required this.product,
    required this.business,
    this.quantity = 1,
  });

  double get subtotal => product.price * quantity;
}
