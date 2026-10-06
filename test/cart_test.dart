// test/cart_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/core/constants/app_limits.dart';
import 'package:app_delivey/data/mock_data.dart';
import 'package:app_delivey/models/business.dart';
import 'package:app_delivey/models/cart.dart';
import 'package:app_delivey/models/product.dart';

void main() {
  final fogon = MockData.businesses[0]; // envío S/ 4.00
  final panaderia = MockData.businesses[1]; // envío S/ 3.00

  Product productById(Business business, String id) =>
      business.products.firstWhere((product) => product.id == id);

  final chicharron = productById(fogon, 'p1'); // S/ 18.00, máximo 3
  final jugo = productById(fogon, 'p3'); // S/ 6.00, máximo 6
  final cecina = productById(fogon, 'p12'); // S/ 20.00, máximo 3
  final panYuca = productById(panaderia, 'p4'); // S/ 2.50, máximo 8
  final cafe = productById(panaderia, 'p14'); // sin máximo propio

  test('el carrito empieza vacío', () {
    final cart = Cart();
    expect(cart.isEmpty, isTrue);
    expect(cart.total, 0);
  });

  test('agregar el mismo producto suma su cantidad', () {
    final cart = Cart()
      ..add(chicharron, fogon)
      ..add(chicharron, fogon, quantity: 2);

    expect(cart.items.length, 1);
    expect(cart.totalQuantity, 3);
    expect(cart.subtotal, 54.00);
  });

  test('el envío se cobra una vez por negocio', () {
    final cart = Cart()
      ..add(chicharron, fogon)
      ..add(jugo, fogon)
      ..add(panYuca, panaderia, quantity: 4);

    expect(cart.subtotal, 18.00 + 6.00 + 10.00);
    expect(cart.deliveryFee, 4.00 + 3.00);
    expect(cart.total, 41.00);
  });

  test('restar hasta 0 quita el producto; eliminar y vaciar funcionan', () {
    final cart = Cart()
      ..add(chicharron, fogon)
      ..add(jugo, fogon);

    cart.decrement(chicharron.id);
    expect(cart.items.map((item) => item.product.id), [jugo.id]);

    cart.increment(jugo.id);
    expect(cart.totalQuantity, 2);

    cart.remove(jugo.id);
    expect(cart.isEmpty, isTrue);

    cart.add(panYuca, panaderia);
    cart.clear();
    expect(cart.isEmpty, isTrue);
  });

  group('límites de pedido', () {
    test('un producto sin máximo propio usa el valor por defecto', () {
      expect(cafe.maxPerOrder, AppLimits.defaultMaxPerProduct);
    });

    test('límite por producto: no pasa del máximo del producto', () {
      final cart = Cart();

      final first = cart.add(chicharron, fogon, quantity: 2);
      expect(first.status, CartAddStatus.added);
      expect(first.addedQuantity, 2);
      expect(cart.canIncrement(chicharron), isTrue);

      final atLimit = cart.increment(chicharron.id);
      expect(atLimit.status, CartAddStatus.added);
      expect(cart.quantityOf(chicharron.id), chicharron.maxPerOrder);
      expect(cart.canIncrement(chicharron), isFalse);

      final blocked = cart.increment(chicharron.id);
      expect(blocked.status, CartAddStatus.productLimitReached);
      expect(blocked.addedQuantity, 0);
      expect(cart.quantityOf(chicharron.id), chicharron.maxPerOrder);
    });

    test('límite por pedido: no pasa de AppLimits.maxPerOrder unidades', () {
      final cart = Cart()
        ..add(panYuca, panaderia, quantity: 8)
        ..add(jugo, fogon, quantity: 2);

      expect(cart.totalQuantity, AppLimits.maxPerOrder);
      expect(cart.isOrderFull, isTrue);
      // El jugo aún no llega a su máximo (6), pero el pedido está lleno.
      expect(cart.canIncrement(jugo), isFalse);

      final increment = cart.increment(jugo.id);
      expect(increment.status, CartAddStatus.orderLimitReached);
      expect(increment.addedQuantity, 0);

      final newProduct = cart.add(chicharron, fogon);
      expect(newProduct.status, CartAddStatus.orderLimitReached);
      expect(cart.quantityOf(chicharron.id), 0);
      expect(cart.totalQuantity, AppLimits.maxPerOrder);
    });

    test('agregar superando el tope agrega solo hasta el límite', () {
      // Superando el máximo del producto: se piden 5, el máximo es 3.
      final cart = Cart();
      final overProduct = cart.add(cecina, fogon, quantity: 5);
      expect(overProduct.status, CartAddStatus.productLimitReached);
      expect(overProduct.addedQuantity, 3);
      expect(cart.quantityOf(cecina.id), 3);

      // Superando el tope del pedido: hay 8 y se piden 3 cecinas (máximo 3).
      final full = Cart()
        ..add(jugo, fogon, quantity: 6)
        ..add(chicharron, fogon, quantity: 2);
      final overOrder = full.add(cecina, fogon, quantity: 3);
      expect(overOrder.status, CartAddStatus.orderLimitReached);
      expect(overOrder.addedQuantity, 2);
      expect(full.totalQuantity, AppLimits.maxPerOrder);
    });
  });
}
