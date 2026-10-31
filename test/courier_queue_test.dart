// test/courier_queue_test.dart
//
// Cola de repartidores (esquema v4): cada repartidor lleva como máximo 2
// pedidos a la vez; si todos están ocupados, el pedido listo espera en cola
// y se asigna solo al primero que se libere. Antes de pagar se revisa que
// haya lugar, y el cliente puede cancelar con reembolso si espera demasiado.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/core/constants/app_limits.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business_panel.dart';
import 'package:app_delivey/models/courier_panel.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/screens/checkout_screen.dart';
import 'package:app_delivey/screens/orders_screen.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;
  late BusinessPanel fogon; // b1
  late CourierPanel carlos; // r1, el único aprobado; ya lleva QX-1042 en camino

  setUp(() async {
    state = await openTestAppState();
    fogon = BusinessPanel(state.database, state.partners, ownerEmail: 'fogon@quillaexpress.test');
    carlos = CourierPanel(state.database, state.partners, courierEmail: 'carlos@quillaexpress.test');
    await carlos.loadOrders();
  });
  tearDown(() => state.database.close());

  /// El Usuario Demo paga un pedido al Fogón. Devuelve el resultado.
  Future<({Order? order, String? error})> placeOrder({PaymentMethod method = PaymentMethod.yapePlin}) async {
    await state.session.login('demo@quillaexpress.test', 'demo123');
    final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
    state.cart.clear();
    state.cart.add(business.products.first, business);
    final result = await state.session.placeOrder(
      cart: state.cart,
      address: 'Av. Ejemplo 100, Quillabamba',
      reference: 'Casa azul',
      method: method,
      cashGiven: method == PaymentMethod.efectivo ? 50 : null,
    );
    if (result.order != null) state.cart.clear();
    return result;
  }

  Future<String> placed({PaymentMethod method = PaymentMethod.yapePlin}) async =>
      (await placeOrder(method: method)).order!.id;

  Future<Order> order(String id) async {
    await fogon.loadOrders();
    return fogon.orders.firstWhere((o) => o.id == id);
  }

  /// El negocio lo marca "listo".
  Future<void> ready(String id) async => expect(await fogon.changeOrderStatus(await order(id), OrderStatus.listo), isNull);

  /// Cambia en el historial la hora en que quedó listo (para simular la espera).
  Future<void> readySince(String id, Duration ago) async {
    final time = DateTime.now().subtract(ago).toIso8601String().substring(0, 19).replaceFirst('T', ' ');
    await state.database.db.update('order_status_history', {'changed_at': time},
        where: "order_id = ? AND status = 'listo'", whereArgs: [int.parse(id.substring(3))]);
  }

  Future<void> deliverQx1042() async {
    await carlos.loadOrders();
    expect(await carlos.markDelivered(carlos.activeDeliveries.firstWhere((o) => o.id == 'QX-1042')), isNull);
  }

  group('cola', () {
    test('con el repartidor lleno, el pedido listo espera y se le asigna al liberarse', () async {
      final first = await placed(), second = await placed();
      await ready(first);
      expect((await order(first)).courierName, 'Carlos Demo', reason: 'tenía cupo: QX-1042 + este = 2');

      await ready(second);
      expect((await order(second)).isWaitingForCourier, isTrue, reason: 'no lleva más de 2 a la vez');

      await deliverQx1042();
      expect((await order(second)).courierName, 'Carlos Demo');
      await carlos.loadOrders();
      expect(carlos.toPickUp.map((o) => o.id), containsAll([first, second]));
    });

    test('se asigna en orden de llegada a la cola', () async {
      final first = await placed();
      await ready(first); // Carlos queda lleno.
      final older = await placed(), newer = await placed();
      await ready(newer);
      await ready(older);
      // "older" quedó listo antes que "newer" (aunque se marcó después).
      await readySince(older, const Duration(minutes: 10));
      await readySince(newer, const Duration(minutes: 5));

      await deliverQx1042();
      expect((await order(older)).courierName, 'Carlos Demo');
      expect((await order(newer)).isWaitingForCourier, isTrue);
    });

    test('un repartidor no disponible no recibe pedidos; al volver recibe la cola', () async {
      final id = await placed();
      expect(await carlos.setAvailable(false), isNull);
      expect(carlos.isAvailable, isFalse);

      await ready(id);
      expect((await order(id)).isWaitingForCourier, isTrue);

      expect(await carlos.setAvailable(true), isNull);
      expect((await order(id)).courierName, 'Carlos Demo');
      expect(carlos.toPickUp.map((o) => o.id), contains(id));
    });

    test('al aprobar a un repartidor nuevo recibe los pedidos en cola', () async {
      final first = await placed(), second = await placed();
      await ready(first);
      await ready(second);
      expect((await order(second)).isWaitingForCourier, isTrue);

      expect(await state.partners.approve('r2'), isNull);
      expect((await order(second)).courierName, 'Luis Demo');
    });
  });

  group('capacidad al pagar', () {
    test('sin repartidores disponibles no deja pagar y el carrito queda igual', () async {
      await carlos.setAvailable(false);
      final result = await placeOrder();
      expect(result.error, 'No hay repartidores disponibles ahora. Intenta en unos minutos.');
      expect(state.cart.isEmpty, isFalse);
    });

    test('con todos los lugares ocupados no deja pagar', () async {
      // 1 repartidor = 2 lugares; los pedidos sin repartidor los ocupan.
      await placed();
      await placed();
      final result = await placeOrder();
      expect(result.error, 'Hay muchos pedidos en este momento. Intenta en unos minutos.');
    });

    test('avisa "alta demanda" cuando quedan pocos lugares', () async {
      final capacity = await state.session.deliveryCapacity();
      expect(capacity.availableCouriers, 1);
      expect(capacity.pendingOrders, 0);
      expect(capacity.blockReason, isNull);
      expect(capacity.highDemand, isTrue, reason: 'quedan 2 lugares');

      const plenty = DeliveryCapacity(availableCouriers: 3, pendingOrders: 1);
      expect(plenty.remaining, 5);
      expect(plenty.highDemand, isFalse);
    });
  });

  group('espera demasiado larga', () {
    test('el cliente puede cancelar con reembolso después de 15 min en cola', () async {
      final first = await placed(), waiting = await placed();
      await ready(first);
      await ready(waiting);

      // Recién entra a la cola: todavía no se puede cancelar.
      await state.session.reloadOrders();
      Order mine() => state.session.currentUserOrders.firstWhere((o) => o.id == waiting);
      expect(await state.session.cancelWaitingOrder(mine()), isNotNull);

      await readySince(waiting, const Duration(minutes: AppLimits.maxQueueWaitMinutes + 1));
      await state.session.reloadOrders();
      expect(mine().waitedTooLong(DateTime.now()), isTrue);
      await fogon.loadOrders();
      expect(fogon.ordersWaitingTooLong().map((o) => o.id), [waiting], reason: 'el negocio lo ve en rojo');

      expect(await state.session.cancelWaitingOrder(mine()), isNull);
      expect(mine().status, OrderStatus.cancelado);
      expect(mine().refundAmount, mine().total, reason: 'pagó con Yape/Plin');
    });

    test('en efectivo no hay reembolso: no se cobró nada', () async {
      final first = await placed(), waiting = await placed(method: PaymentMethod.efectivo);
      await ready(first);
      await ready(waiting);
      await readySince(waiting, const Duration(minutes: AppLimits.maxQueueWaitMinutes + 1));
      await state.session.reloadOrders();
      final mine = state.session.currentUserOrders.firstWhere((o) => o.id == waiting);

      expect(await state.session.cancelWaitingOrder(mine), isNull);
      final cancelled = state.session.currentUserOrders.firstWhere((o) => o.id == waiting);
      expect(cancelled.status, OrderStatus.cancelado);
      expect(cancelled.refundAmount, isNull);
    });

    test('un pedido con repartidor no lo cancela el cliente', () async {
      final id = await placed();
      await ready(id);
      await readySince(id, const Duration(minutes: 30));
      await state.session.reloadOrders();
      final mine = state.session.currentUserOrders.firstWhere((o) => o.id == id);
      expect(mine.waitedTooLong(DateTime.now()), isFalse, reason: 'ya tiene repartidor');
      expect(await state.session.cancelWaitingOrder(mine), isNotNull);
    });
  });

  group('pantallas del cliente', () {
    Future<void> open(WidgetTester tester, Widget screen) async {
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await state.session.login('demo@quillaexpress.test', 'demo123');
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first)).push(MaterialPageRoute(builder: (_) => screen));
      await tester.pumpAndSettle();
    }

    testWidgets('el pago avisa "alta demanda" y deja pagar', (tester) async {
      final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
      state.cart.add(business.products.first, business);
      await open(tester, const CheckoutScreen());

      expect(find.text('Alta demanda: tu pedido puede demorar un poco más.'), findsOneWidget);
      final pay = tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Confirmar y pagar · S/ 22.00'));
      expect(pay.onPressed, isNotNull);
    });

    testWidgets('sin repartidores disponibles el botón de pagar se desactiva', (tester) async {
      await carlos.setAvailable(false);
      final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
      state.cart.add(business.products.first, business);
      await open(tester, const CheckoutScreen());

      expect(find.text('No hay repartidores disponibles ahora. Intenta en unos minutos.'), findsOneWidget);
      expect(find.text('No se te cobrará nada. Tu carrito se queda guardado.'), findsOneWidget);
      final pay = tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Confirmar y pagar · S/ 22.00'));
      expect(pay.onPressed, isNull);

      // El repartidor vuelve: "Volver a revisar" habilita el pago.
      await carlos.setAvailable(true);
      await tester.tap(find.text('Volver a revisar'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Confirmar y pagar · S/ 22.00')).onPressed,
        isNotNull,
      );
    });

    testWidgets('Mis Pedidos muestra la espera y, pasados 15 min, cancelar con reembolso', (tester) async {
      final first = await placed(), waiting = await placed();
      await ready(first);
      await ready(waiting);
      await readySince(waiting, const Duration(minutes: AppLimits.maxQueueWaitMinutes + 5));
      await state.session.reloadOrders();
      await open(tester, const OrdersScreen());

      expect(find.text('Buscando repartidor'), findsWidgets);
      expect(find.textContaining('estamos buscando un repartidor'), findsOneWidget);

      await tester.tap(find.text('Cancelar y recibir reembolso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Pedido $waiting cancelado. Reembolso en camino.'), findsOneWidget);
      expect(find.text('Reembolsado S/ 22.00 a tu Yape / Plin (simulado).'), findsOneWidget);
    });
  });
}
