// test/delivery_tracking_test.dart
//
// Seguimiento del pedido en el mapa: posición simulada del repartidor y
// pantalla "Seguir mi pedido" del cliente.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business_panel.dart';
import 'package:app_delivey/models/courier_panel.dart';
import 'package:app_delivey/models/delivery_simulation.dart';
import 'package:app_delivey/models/geo_point.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/screens/order_tracking_screen.dart';
import 'package:app_delivey/screens/orders_screen.dart';

import 'helpers/test_database.dart';

void main() {
  group('posición simulada del repartidor', () {
    const negocio = (latitude: -12.8629, longitude: -72.6919);
    const casa = (latitude: -12.8700, longitude: -72.6919); // ~790 m al sur
    final pickedUp = DateTime(2026, 10, 25, 12, 0);

    Order order(OrderStatus status) => Order(
          id: 'QX-2000',
          businessName: 'Negocio',
          date: '25/10/2026',
          items: const [],
          total: 10,
          status: status,
          businessLocation: negocio,
          deliveryLocation: casa,
          history: [
            (status: OrderStatus.enPreparacion, changedAt: '2026-10-25 11:40:00'),
            (status: OrderStatus.listo, changedAt: '2026-10-25 11:55:00'),
            if (status != OrderStatus.listo) (status: OrderStatus.enCamino, changedAt: '2026-10-25 12:00:00'),
          ],
        );

    test('el viaje dura según la distancia, a 15 km/h', () {
      final trip = DeliverySimulation.tripDuration(negocio, casa);
      expect(trip.inSeconds, inInclusiveRange(185, 195)); // ~790 m a 4,17 m/s
      expect(DeliverySimulation.tripDuration(negocio, negocio), DeliverySimulation.minimumTrip);
    });

    test('sale del negocio, avanza y llega al punto de entrega', () {
      final trip = DeliverySimulation.tripDuration(negocio, casa);

      final start = DeliverySimulation.at(order(OrderStatus.enCamino), pickedUp)!;
      expect(start.position, negocio);
      expect(start.progress, 0);

      final half = DeliverySimulation.at(order(OrderStatus.enCamino), pickedUp.add(trip ~/ 2))!;
      expect(half.progress, closeTo(0.5, 0.01));
      expect(GeoPoints.distanceMeters(half.position, negocio), closeTo(GeoPoints.distanceMeters(negocio, casa) / 2, 5));
      expect(half.remaining.inSeconds, closeTo(trip.inSeconds / 2, 1));

      final end = DeliverySimulation.at(order(OrderStatus.enCamino), pickedUp.add(trip * 3))!;
      expect(end.position, casa);
      expect(end.progress, 1);
      expect(end.remaining, Duration.zero);
    });

    test('si no está en camino, no hay repartidor en el mapa', () {
      expect(DeliverySimulation.at(order(OrderStatus.listo), pickedUp), isNull);
      expect(DeliverySimulation.at(order(OrderStatus.entregado), pickedUp), isNull);
    });
  });

  group('pantalla "Seguir mi pedido"', () {
    late AppState state;

    /// Pedido del Usuario Demo al Fogón, llevado hasta [status].
    Future<String> orderAt(OrderStatus status) async {
      await state.session.login('demo@quillaexpress.test', 'demo123');
      final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
      state.cart.add(business.products.first, business);
      final placed = await state.session.placeOrder(
        cart: state.cart,
        address: 'Av. Ejemplo 100',
        reference: 'Casa azul',
        method: PaymentMethod.yapePlin,
        deliveryLocation: (latitude: -12.8660, longitude: -72.6930),
      );
      state.cart.clear();
      final id = placed.order!.id;

      if (status != OrderStatus.enPreparacion) {
        final fogon = BusinessPanel(state.database, state.partners, ownerEmail: 'fogon@quillaexpress.test');
        await fogon.loadOrders();
        await fogon.changeOrderStatus(fogon.orders.firstWhere((o) => o.id == id), OrderStatus.listo);
      }
      if (status == OrderStatus.enCamino) {
        final carlos = CourierPanel(state.database, state.partners, courierEmail: 'carlos@quillaexpress.test');
        await carlos.loadOrders();
        await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id));
      }
      await state.session.reloadOrders();
      return id;
    }

    Future<void> openTracking(WidgetTester tester, String id) async {
      tester.view.physicalSize = const Size(500, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: id)));
      await tester.pumpAndSettle();
    }

    /// La pantalla tiene un temporizador: se cierra al terminar cada prueba.
    Future<void> close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

    setUp(() async => state = await openTestAppState());

    testWidgets('en preparación: negocio y punto de entrega, sin repartidor', (tester) async {
      final id = await orderAt(OrderStatus.enPreparacion);
      await openTracking(tester, id);

      expect(find.text('Se está preparando'), findsOneWidget);
      expect(find.byTooltip('Restaurante El Fogón Quillabambino'), findsOneWidget);
      expect(find.byTooltip('Tu dirección'), findsOneWidget);
      expect(find.byTooltip('Carlos Demo'), findsNothing);
      await close(tester);
    });

    testWidgets('listo: el repartidor va a recogerlo', (tester) async {
      final id = await orderAt(OrderStatus.listo);
      await openTracking(tester, id);
      expect(find.text('Carlos Demo va al negocio a recogerlo.'), findsOneWidget);
      expect(find.byTooltip('Carlos Demo'), findsNothing);
      await close(tester);
    });

    testWidgets('en camino: el repartidor aparece en el mapa con el tiempo que falta', (tester) async {
      final id = await orderAt(OrderStatus.enCamino);
      await openTracking(tester, id);

      expect(find.text('En camino'), findsWidgets);
      expect(find.textContaining('Carlos Demo lleva tu pedido · llega en ~'), findsOneWidget);
      expect(find.byTooltip('Carlos Demo'), findsOneWidget);
      expect(find.textContaining('simulada para la demostración'), findsOneWidget);

      // El temporizador sigue moviendo al repartidor sin errores.
      await tester.pump(const Duration(seconds: 3));
      expect(find.byTooltip('Carlos Demo'), findsOneWidget);
      await close(tester);
    });

    testWidgets('"Actualizar estado" muestra lo que marcó el repartidor', (tester) async {
      final id = await orderAt(OrderStatus.listo);
      await openTracking(tester, id);
      expect(find.text('Listo para recoger'), findsWidgets);

      // El repartidor lo recoge (en otro lugar de la app).
      final carlos = CourierPanel(state.database, state.partners, courierEmail: 'carlos@quillaexpress.test');
      await carlos.loadOrders();
      await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id));

      await tester.tap(find.byTooltip('Actualizar estado'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Carlos Demo'), findsOneWidget);
      await close(tester);
    });

    testWidgets('Mis Pedidos tiene "Seguir mi pedido" solo en pedidos en curso', (tester) async {
      final id = await orderAt(OrderStatus.enCamino);
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => const OrdersScreen()));
      await tester.pumpAndSettle();

      // El nuevo y QX-1042 están en camino; QX-1038 (entregado) y QX-1031 (cancelado) no.
      expect(find.text('Seguir mi pedido'), findsNWidgets(2));
      await tester.tap(find.text('Seguir mi pedido').first);
      await tester.pumpAndSettle();
      expect(find.text('Pedido $id'), findsOneWidget);
      await close(tester);
    });
  });
}
