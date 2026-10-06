// test/cart_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/data/mock_data.dart';
import 'package:app_delivey/models/cart.dart';

void main() {
  final fogon = MockData.businesses[0]; // envío S/ 4.00
  final panaderia = MockData.businesses[1]; // envío S/ 3.00
  final chicharron = fogon.products[0]; // S/ 18.00
  final jugo = fogon.products[2]; // S/ 6.00
  final panYuca = panaderia.products[0]; // S/ 2.50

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
}
