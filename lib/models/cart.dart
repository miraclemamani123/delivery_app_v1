// lib/models/cart.dart

import 'package:flutter/foundation.dart';
import '../core/constants/app_limits.dart';
import 'business.dart';
import 'cart_item.dart';
import 'product.dart';

/// Qué pasó al intentar agregar unidades al carrito.
enum CartAddStatus {
  /// Se agregaron todas las unidades pedidas.
  added,

  /// Se agregó menos de lo pedido (o nada) por el máximo del producto.
  productLimitReached,

  /// Se agregó menos de lo pedido (o nada) por el tope del pedido completo.
  orderLimitReached,
}

class CartAddResult {
  final CartAddStatus status;

  /// Unidades que realmente entraron al carrito (puede ser 0).
  final int addedQuantity;

  const CartAddResult(this.status, this.addedQuantity);

  bool get wasLimited => status != CartAddStatus.added;
}

/// Estado del carrito. Avisa a la interfaz con notifyListeners()
/// cada vez que cambia (sin paquetes externos).
class Cart extends ChangeNotifier {
  final List<CartItem> _items = [];

  List<CartItem> get items => List.unmodifiable(_items);

  bool get isEmpty => _items.isEmpty;

  /// Cantidad total de unidades (para el contador del ícono).
  int get totalQuantity => _items.fold(0, (sum, item) => sum + item.quantity);

  /// true cuando el pedido llegó a AppLimits.maxPerOrder unidades.
  bool get isOrderFull => totalQuantity >= AppLimits.maxPerOrder;

  double get subtotal => _items.fold(0, (sum, item) => sum + item.subtotal);

  /// Se cobra un envío por cada negocio distinto del carrito.
  double get deliveryFee {
    final businesses = {for (final item in _items) item.business.id: item.business};
    return businesses.values.fold(0, (sum, business) => sum + business.deliveryFee);
  }

  double get total => subtotal + deliveryFee;

  /// Tiempo estimado: el del negocio más lento del carrito (ej. "30-40 min").
  String get estimatedDeliveryTime {
    String slowest = '';
    var slowestMinutes = -1;
    for (final item in _items) {
      final time = item.business.deliveryTime;
      final numbers = RegExp(r'\d+').allMatches(time).map((m) => int.parse(m.group(0)!));
      final minutes = numbers.isEmpty ? 0 : numbers.last;
      if (minutes > slowestMinutes) {
        slowestMinutes = minutes;
        slowest = time;
      }
    }
    return slowest;
  }

  int quantityOf(String productId) => _find(productId)?.quantity ?? 0;

  /// Se puede sumar una unidad más sin pasar ningún tope.
  bool canIncrement(Product product) =>
      quantityOf(product.id) < product.maxPerOrder && !isOrderFull;

  /// Agrega hasta [quantity] unidades respetando el máximo del producto
  /// y el tope del pedido. Si no entran todas, agrega hasta el límite.
  CartAddResult add(Product product, Business business, {int quantity = 1}) {
    final productRoom = product.maxPerOrder - quantityOf(product.id);
    final orderRoom = AppLimits.maxPerOrder - totalQuantity;
    final room = productRoom < orderRoom ? productRoom : orderRoom;
    final toAdd = quantity.clamp(0, room < 0 ? 0 : room);

    if (toAdd > 0) {
      final item = _find(product.id);
      if (item != null) {
        item.quantity += toAdd;
      } else {
        _items.add(CartItem(product: product, business: business, quantity: toAdd));
      }
      notifyListeners();
    }

    if (toAdd == quantity) return CartAddResult(CartAddStatus.added, toAdd);
    final status = orderRoom < productRoom
        ? CartAddStatus.orderLimitReached
        : CartAddStatus.productLimitReached;
    return CartAddResult(status, toAdd);
  }

  /// Suma una unidad (botón "+" del carrito), con las mismas validaciones.
  CartAddResult increment(String productId) {
    final item = _find(productId);
    if (item == null) return const CartAddResult(CartAddStatus.added, 0);
    return add(item.product, item.business);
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
