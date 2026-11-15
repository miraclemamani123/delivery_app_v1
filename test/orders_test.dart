// test/orders_test.dart
//
// Pedidos y pagos en la base: pedido, detalle y pago en una sola transacción;
// si la base rechaza algo, no queda nada guardado y se muestra el motivo.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:app_delivey/data/orders_dao.dart';
import 'package:app_delivey/data/mock_data.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business.dart';
import 'package:app_delivey/models/cart_item.dart';
import 'package:app_delivey/models/geo_point.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/models/product.dart';
import 'package:app_delivey/screens/checkout_screen.dart';
import 'package:app_delivey/screens/order_success_screen.dart';
import 'package:app_delivey/screens/orders_screen.dart';
import 'package:app_delivey/screens/payment_processing_screen.dart';
import 'package:app_delivey/services/location_service.dart';
import 'package:app_delivey/widgets/app_map.dart';

import 'helpers/fake_location_backend.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;

  // Negocios y productos tal como los lee la app de la base.
  Business business(String id) => state.partners.approvedBusinesses.firstWhere((b) => b.id == id);
  Product product(Business business, String id) => business.products.firstWhere((p) => p.id == id);

  Future<int> count(String table) async =>
      (await state.database.db.rawQuery('SELECT COUNT(*) AS n FROM $table')).first['n'] as int;

  Future<({Order? order, String? error})> pay({
    PaymentMethod method = PaymentMethod.efectivo,
    double? cashGiven,
  }) =>
      state.session.placeOrder(
        cart: state.cart,
        address: 'Av. Ejemplo 100, Quillabamba',
        reference: 'Casa azul',
        method: method,
        cashGiven: cashGiven,
      );

  group('modelo', () {
    setUp(() async {
      state = await openTestAppState();
      await state.session.login('demo@quillaexpress.test', 'demo123');
    });
    tearDown(() => state.database.close());

    test('los pedidos de ejemplo son del Usuario Demo', () {
      expect(state.session.currentUserOrders.map((order) => order.id), ['QX-1042', 'QX-1038', 'QX-1031']);
      final delivered = state.session.currentUserOrders[1];
      expect(delivered.status, OrderStatus.entregado);
      expect(delivered.items, ['6 x Pan de Yuca', '1 x Queque de Plátano']);
      expect(delivered.cashGiven, 30.00);
      expect(delivered.changeDue, 4.00);
    });

    test('pagar en efectivo guarda pedido, detalle y pago con su vuelto', () async {
      final fogon = business('b1');
      state.cart
        ..add(product(fogon, 'p1'), fogon, quantity: 2) // 2 x 18.00
        ..add(product(fogon, 'p3'), fogon); // 1 x 6.00

      final result = await pay(cashGiven: 50);

      expect(result.error, isNull);
      final order = result.order!;
      expect(order.id, 'QX-1043');
      expect(order.businessName, fogon.name);
      expect(order.items, ['2 x Chicharrón de Cerdo', '1 x Jugo de Cocona']);
      expect(order.total, 42.00 + 4.00);
      expect(order.status, OrderStatus.enPreparacion);
      expect(order.changeDue, 4.00);
      expect(order.address, 'Av. Ejemplo 100, Quillabamba (Casa azul)');

      final payment = (await state.database.db.query('payments', where: 'order_id = 1043')).single;
      expect(payment['method'], 'efectivo');
      expect(payment['amount_cents'], 4600);
      expect(payment['cash_given_cents'], 5000);
      expect(payment['change_cents'], 400);
      expect(state.session.currentUserOrders.first.id, 'QX-1043');
    });

    test('el pedido guarda el punto de entrega que marcó el cliente', () async {
      final fogon = business('b1');
      state.cart.add(product(fogon, 'p1'), fogon);
      const point = (latitude: -12.8655, longitude: -72.6911);

      final result = await state.session.placeOrder(
        cart: state.cart,
        address: 'Av. Ejemplo 100',
        reference: 'Casa azul',
        method: PaymentMethod.yapePlin,
        deliveryLocation: point,
      );

      expect(result.order!.deliveryLocation, point);
      expect(result.order!.businessLocation, fogon.location);
    });

    test('con tarjeta no se guarda ningún dato de la tarjeta', () async {
      final farmacia = business('b4');
      state.cart.add(farmacia.products.first, farmacia);

      final result = await pay(method: PaymentMethod.tarjeta);

      expect(result.error, isNull);
      final columns = await state.database.db.rawQuery('PRAGMA table_info(payments)');
      expect(columns.map((column) => column['name']),
          ['id', 'order_id', 'method', 'amount_cents', 'cash_given_cents', 'change_cents', 'paid_at']);
      final payment = (await state.database.db.query('payments', where: 'order_id = 1043')).single;
      expect(payment['cash_given_cents'], isNull);
      expect(payment['change_cents'], isNull);
    });

    test('los números son correlativos y los pedidos siguen al volver a entrar', () async {
      final panaderia = business('b2');
      state.cart.add(product(panaderia, 'p4'), panaderia);
      expect((await pay(method: PaymentMethod.yapePlin)).order!.id, 'QX-1043');
      expect((await pay(method: PaymentMethod.yapePlin)).order!.id, 'QX-1044');

      // Otro usuario no los ve.
      state.session.logout();
      await state.session.login('admin@quillaexpress.test', 'admin123');
      expect(state.session.currentUserOrders, isEmpty);

      state.session.logout();
      await state.session.login('demo@quillaexpress.test', 'demo123');
      expect(state.session.currentUserOrders.take(2).map((order) => order.id), ['QX-1044', 'QX-1043']);
    });

    test('una cuenta que no es de cliente no puede hacer pedidos', () async {
      final fogon = business('b1');
      state.cart.add(product(fogon, 'p1'), fogon);
      state.session.logout();
      await state.session.login('fogon@quillaexpress.test', 'demo123');

      final result = await pay(cashGiven: 50);

      expect(result.order, isNull);
      expect(result.error, 'Esta es una cuenta de negocio. Para comprar, usa una cuenta de cliente.');
      expect(await count('orders'), 3);
      expect(state.cart.totalQuantity, 1);
    });

    test('si el negocio fue suspendido, la base rechaza el pedido y no guarda nada', () async {
      final fogon = business('b1');
      state.cart.add(product(fogon, 'p1'), fogon);
      await state.partners.suspend('b1');

      final result = await pay(cashGiven: 50);

      expect(result.order, isNull);
      expect(result.error, 'Este negocio no está disponible para pedidos');
      expect(await count('orders'), 3);
      expect(state.cart.totalQuantity, 1, reason: 'el carrito queda igual');
    });

    test('si el precio cambió en la base, se rechaza con un mensaje claro', () async {
      final fogon = business('b1');
      state.cart.add(product(fogon, 'p1'), fogon);
      await state.database.db.update('products', {'price_cents': 2000}, where: 'id = 1');

      final result = await pay(cashGiven: 50);

      expect(result.error, 'El nombre o el precio no coinciden con el producto');
      expect(await count('orders'), 3);
      expect(await count('order_items'), 5);
    });

    group('la base también hace cumplir las reglas del docente', () {
      // El carrito ya no deja pasar estos casos; aquí se salta el carrito para
      // comprobar que, aunque la app tuviera un error, la base los rechaza.
      late OrdersDao dao;
      setUp(() => dao = OrdersDao(state.database));

      Future<String> rejected(List<CartItem> items) async {
        try {
          await dao.placeOrder(
            customerEmail: 'demo@quillaexpress.test',
            items: items,
            address: 'Av. Ejemplo 100',
            reference: 'Casa azul',
            method: PaymentMethod.yapePlin,
          );
        } on DatabaseException catch (error) {
          return error.toString();
        }
        fail('la base debía rechazar el pedido');
      }

      test('máximo por producto (4 chicharrones, máximo 3)', () async {
        final fogon = business('b1');
        final error = await rejected([CartItem(product: product(fogon, 'p1'), business: fogon, quantity: 4)]);
        expect(error, contains('Se superó el máximo de unidades de este producto por pedido'));
        expect(await count('orders'), 3, reason: 'la transacción se deshizo');
      });

      test('máximo 10 unidades en el pedido', () async {
        final fogon = business('b1');
        final error = await rejected([
          CartItem(product: product(fogon, 'p3'), business: fogon, quantity: 6),
          CartItem(product: product(fogon, 'p1'), business: fogon, quantity: 3),
          CartItem(product: product(fogon, 'p12'), business: fogon, quantity: 2),
        ]);
        expect(error, contains('Un pedido no puede tener más de 10 unidades'));
        expect(await count('orders'), 3);
        expect(await count('order_items'), 5);
      });

      test('un solo negocio por pedido', () async {
        final fogon = business('b1');
        final panaderia = business('b2');
        final error = await rejected([
          CartItem(product: product(fogon, 'p1'), business: fogon, quantity: 1),
          CartItem(product: product(panaderia, 'p4'), business: fogon, quantity: 1),
        ]);
        expect(error, contains('Un pedido solo puede tener productos de un mismo negocio'));
      });
    });
  });

  group('pantallas', () {
    Future<void> openCheckout(WidgetTester tester, {FakeLocationBackend? gps}) async {
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      state = await openTestAppState();
      if (gps != null) LocationService.backend = gps; // openTestAppState lo deja sin GPS
      await state.session.login('demo@quillaexpress.test', 'demo123');
      final panaderia = business('b2');
      state.cart.add(product(panaderia, 'p4'), panaderia, quantity: 2); // 5.00 + 3.00 de envío
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => const CheckoutScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, '¿Con cuánto pagas?'), '10');
      await tester.pump();
    }

    Future<void> confirm(WidgetTester tester) async {
      final button = find.textContaining('Confirmar y pagar');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
    }

    testWidgets('pagar guarda el pedido y Mis Pedidos lo muestra', (tester) async {
      await openCheckout(tester);
      await confirm(tester);
      await tester.pump(PaymentProcessingScreen.processingTime);
      await tester.pumpAndSettle();

      expect(find.byType(OrderSuccessScreen), findsOneWidget);
      expect(find.textContaining('QX-1043'), findsWidgets);
      expect(state.cart.isEmpty, isTrue);
      // Sin tocar el mapa, se guarda el punto de entrega de ejemplo.
      expect(state.session.currentUserOrders.first.deliveryLocation, MockData.sampleDeliveryLocation);

      Navigator.of(tester.element(find.byType(Scaffold).last))
          .push(MaterialPageRoute(builder: (_) => const OrdersScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Pedido QX-1043'), findsOneWidget);
      expect(find.text('Pedido QX-1042'), findsOneWidget);
    });

    testWidgets('tocar el mapa cambia el punto de entrega del pedido', (tester) async {
      await openCheckout(tester);
      final map = find.byType(AppMap);
      await tester.ensureVisible(map);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopLeft(map) + const Offset(40, 40));
      // El mapa espera a ver si es un doble toque antes de confirmar el toque.
      await tester.pump(const Duration(milliseconds: 500));

      await confirm(tester);
      await tester.pump(PaymentProcessingScreen.processingTime);
      await tester.pumpAndSettle();

      final saved = state.session.currentUserOrders.first.deliveryLocation!;
      expect(saved, isNot(MockData.sampleDeliveryLocation));
      expect(GeoPoints.distanceMeters(saved, MockData.sampleDeliveryLocation), lessThan(1000));
    });

    testWidgets('sin GPS (escritorio) no aparece "Usar mi ubicación actual"', (tester) async {
      await openCheckout(tester);
      expect(find.text('Usar mi ubicación actual'), findsNothing);
      expect(find.byType(AppMap), findsOneWidget, reason: 'se sigue tocando el mapa');
    });

    testWidgets('"Usar mi ubicación actual" mueve el punto a la posición del GPS', (tester) async {
      final gps = FakeLocationBackend(position: (latitude: -12.8610, longitude: -72.6950));
      await openCheckout(tester, gps: gps);

      final button = find.text('Usar mi ubicación actual');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.textContaining('marcamos tu ubicación actual'), findsOneWidget);

      await confirm(tester);
      await tester.pump(PaymentProcessingScreen.processingTime);
      await tester.pumpAndSettle();
      expect(state.session.currentUserOrders.first.deliveryLocation, gps.position);
    });

    testWidgets('sin permiso de ubicación, el punto queda igual y se avisa', (tester) async {
      final gps = FakeLocationBackend(
        permission: LocationPermission.denied,
        permissionAfterRequest: LocationPermission.denied,
      );
      await openCheckout(tester, gps: gps);

      final button = find.text('Usar mi ubicación actual');
      await tester.ensureVisible(button);
      await tester.tap(button);
      // Con el diálogo abierto el botón muestra un indicador que gira: no se
      // puede esperar a que todo quede quieto.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Buscando tu ubicación…'), findsOneWidget);
      await tester.tap(find.text('Continuar')); // diálogo propio → permiso del sistema (negado)
      await tester.pumpAndSettle();
      expect(find.textContaining('No diste permiso de ubicación. Marca el punto tocando el mapa.'), findsOneWidget);

      await confirm(tester);
      await tester.pump(PaymentProcessingScreen.processingTime);
      await tester.pumpAndSettle();
      expect(state.session.currentUserOrders.first.deliveryLocation, MockData.sampleDeliveryLocation);
    });

    testWidgets('si la base rechaza el pedido, muestra el motivo y no se cierra', (tester) async {
      await openCheckout(tester);
      // El precio cambió en la base mientras el pedido estaba en el carrito.
      await state.database.db.update('products', {'price_cents': 300}, where: 'id = 4');

      await confirm(tester);
      await tester.pumpAndSettle();

      expect(find.textContaining('El nombre o el precio no coinciden con el producto'), findsOneWidget);
      expect(find.byType(CheckoutScreen), findsOneWidget);
      expect(state.cart.totalQuantity, 2);
      expect(await count('orders'), 3);
    });
  });
}
