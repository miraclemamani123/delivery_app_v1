// lib/widgets/cart_scope.dart

import 'package:flutter/widgets.dart';
import '../models/cart.dart';

/// Pone el carrito a disposición de toda la app.
///
/// - CartScope.of(context): lee el carrito y se reconstruye cuando cambia
///   (para contadores, listas y totales).
/// - CartScope.read(context): solo lee, sin reconstruir
///   (para botones como "Agregar").
class CartScope extends InheritedNotifier<Cart> {
  const CartScope({super.key, required Cart cart, required super.child})
      : super(notifier: cart);

  static Cart of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<CartScope>();
    assert(scope != null, 'No hay un CartScope encima de este widget.');
    return scope!.notifier!;
  }

  static Cart read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<CartScope>();
    assert(scope != null, 'No hay un CartScope encima de este widget.');
    return scope!.notifier!;
  }
}
