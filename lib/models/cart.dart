// lib/models/cart.dart

import 'package:flutter/foundation.dart';
import 'business.dart';
import 'cart_item.dart';
import 'product.dart';

/// Estado del carrito. Avisa a la interfaz con notifyListeners()
/// cada vez que cambia (sin paquetes externos).
class Cart extends ChangeNotifier {
  final List<CartItem> _items = [];

  List<CartItem> get items => List.unmodifiable(_items);

  bool get isEmpty => _items.isEmpty;

  /// Cantidad total de unidades (para el contador del ícono).
  int get totalQuantity => _items.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal => _items.fold(0, (sum, item) => sum + item.subtotal);

  /// Se cobra un envío por cada negocio distinto del carrito.
  double get deliveryFee {
    final businesses = {for (final item in _items) item.business.id: item.business};
    return businesses.values.fold(0, (sum, business) => sum + business.deliveryFee);
  }

  double get total => subtotal + deliveryFee;

  void add(Product product, Business business, {int quantity = 1}) {
    final item = _find(product.id);
    if (item != null) {
      item.quantity += quantity;
    } else {
      _items.add(CartItem(product: product, business: business, quantity: quantity));
    }
    notifyListeners();
  }

  void increment(String productId) {
    final item = _find(productId);
    if (item == null) return;
    item.quantity++;
    notifyListeners();
  }

  /// Resta una unidad; si llega a 0, el producto sale del carrito.
  void decrement(String productId) {
    final item = _find(productId);
    if (item == null) return;
    if (item.quantity > 1) {
      item.quantity--;
    } else {
      _items.remove(item);
    }
    notifyListeners();
  }

  void remove(String productId) {
    _items.removeWhere((item) => item.product.id == productId);
    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }

  CartItem? _find(String productId) {
    for (final item in _items) {
      if (item.product.id == productId) return item;
    }
    return null;
  }
}
