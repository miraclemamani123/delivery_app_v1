// test/cart_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/core/constants/app_limits.dart';
import 'package:app_delivey/data/mock_data.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/business.dart';
import 'package:app_delivey/models/cart.dart';
import 'package:app_delivey/models/product.dart';
import 'package:app_delivey/screens/product_detail_screen.dart';
import 'package:app_delivey/widgets/cart_scope.dart';

import 'helpers/test_database.dart';

void main() {
  final fogon = MockData.businesses[0]; // envío S/ 4.00
  final panaderia = MockData.businesses[1]; // envío S/ 3.00

  Product productById(Business business, String id) =>
      business.products.firstWhere((product) => product.id == id);

  final chicharron = productById(fogon, 'p1'); // S/ 18.00, máximo 3
  final jugo = productById(fogon, 'p3'); // S/ 6.00, máximo 6
  final cecina = productById(fogon, 'p12'); // S/ 20.00, máximo 3
  final sopa = productById(fogon, 'p2'); // S/ 12.00, máximo 3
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

  test('el envío es el del único negocio del pedido', () {
    final cart = Cart()
      ..add(chicharron, fogon)
      ..add(jugo, fogon);

    expect(cart.business?.id, fogon.id);
    expect(cart.subtotal, 18.00 + 6.00);
    expect(cart.deliveryFee, 4.00);
    expect(cart.total, 28.00);
    expect(cart.estimatedDeliveryTime, fogon.deliveryTime);

    cart.clear();
    expect(cart.business, isNull);
    expect(cart.deliveryFee, 0);
  });

  group('un pedido pertenece a un solo negocio', () {
    test('sin vaciar: no agrega productos de otro negocio', () {
      final cart = Cart()..add(chicharron, fogon, quantity: 2);

      final result = cart.add(panYuca, panaderia, quantity: 3);

      expect(result.status, CartAddStatus.differentBusiness);
      expect(result.addedQuantity, 0);
      expect(result.wasLimited, isTrue);
      expect(cart.items.map((item) => item.product.id), [chicharron.id]);
      expect(cart.totalQuantity, 2);
      expect(cart.deliveryFee, fogon.deliveryFee);
    });

    test('vaciando: queda solo el producto del nuevo negocio y su envío', () {
      final cart = Cart()
        ..add(chicharron, fogon, quantity: 2)
        ..add(jugo, fogon);

      final result = cart.clearAndAdd(panYuca, panaderia, quantity: 3);

      expect(result.status, CartAddStatus.added);
      expect(result.addedQuantity, 3);
      expect(cart.business?.id, panaderia.id);
      expect(cart.items.map((item) => item.product.id), [panYuca.id]);
      expect(cart.totalQuantity, 3);
      expect(cart.deliveryFee, panaderia.deliveryFee);
      expect(cart.total, 7.50 + 3.00);
    });

    test('vaciando se respetan los límites de pedido', () {
      final cart = Cart()..add(jugo, fogon, quantity: 6);

      final result = cart.clearAndAdd(panYuca, panaderia, quantity: 12);

      expect(result.status, CartAddStatus.productLimitReached);
      expect(result.addedQuantity, panYuca.maxPerOrder);
      expect(cart.business?.id, panaderia.id);
      expect(cart.totalQuantity, panYuca.maxPerOrder);
    });

    test('tras vaciar el carrito se puede pedir de otro negocio', () {
      final cart = Cart()..add(chicharron, fogon);
      cart.remove(chicharron.id);

      expect(cart.add(panYuca, panaderia).status, CartAddStatus.added);
      expect(cart.business?.id, panaderia.id);
    });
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
        ..add(jugo, fogon, quantity: 6)
        ..add(chicharron, fogon, quantity: 3)
        ..add(cecina, fogon);

      expect(cart.totalQuantity, AppLimits.maxPerOrder);
      expect(cart.isOrderFull, isTrue);
      // La cecina aún no llega a su máximo (3), pero el pedido está lleno.
      expect(cart.canIncrement(cecina), isFalse);

      final increment = cart.increment(cecina.id);
      expect(increment.status, CartAddStatus.orderLimitReached);
      expect(increment.addedQuantity, 0);

      final newProduct = cart.add(sopa, fogon);
      expect(newProduct.status, CartAddStatus.orderLimitReached);
      expect(cart.quantityOf(sopa.id), 0);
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

  group('diálogo de cambio de negocio en el detalle de producto', () {
    Future<Cart> openProduct(WidgetTester tester) async {
      tester.view.physicalSize = const Size(500, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(QuillaExpressApp(database: await openTestDatabase()));
      final context = tester.element(find.byType(Scaffold));
      final cart = CartScope.read(context)..add(chicharron, fogon, quantity: 2);
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ProductDetailScreen(product: panYuca, business: panaderia),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Agregar ·'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tu carrito tiene productos de ${fogon.name}. '
            '¿Quieres vaciarlo y agregar este producto de ${panaderia.name}?'),
        findsOneWidget,
      );
      return cart;
    }

    testWidgets('Cancelar deja el carrito como estaba', (tester) async {
      final cart = await openProduct(tester);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(cart.business?.id, fogon.id);
      expect(cart.quantityOf(chicharron.id), 2);
      expect(cart.quantityOf(panYuca.id), 0);
    });

    testWidgets('Vaciar y agregar cambia el pedido al nuevo negocio', (tester) async {
      final cart = await openProduct(tester);

      await tester.tap(find.text('Vaciar y agregar'));
      await tester.pumpAndSettle();

      expect(cart.business?.id, panaderia.id);
      expect(cart.quantityOf(chicharron.id), 0);
      expect(cart.quantityOf(panYuca.id), 1);
      expect(find.textContaining('Agregado al carrito'), findsOneWidget);
    });
  });
}
