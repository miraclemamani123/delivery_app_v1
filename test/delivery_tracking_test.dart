// test/delivery_tracking_test.dart
//
// Seguimiento del pedido en el mapa: posición simulada del repartidor y
// pantalla "Seguir mi pedido" del cliente.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'package:app_delivey/core/constants/app_limits.dart';
import 'package:app_delivey/data/orders_dao.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business_panel.dart';
import 'package:app_delivey/models/courier_panel.dart';
import 'package:app_delivey/models/delivery_simulation.dart';
import 'package:app_delivey/models/geo_point.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/screens/order_tracking_screen.dart';
import 'package:app_delivey/screens/orders_screen.dart';
import 'package:app_delivey/services/location_service.dart';

import 'helpers/fake_location_backend.dart';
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

  group('posición real del repartidor (GPS) o estimada', () {
    const negocio = (latitude: -12.8629, longitude: -72.6919);
    const casa = (latitude: -12.8700, longitude: -72.6919); // ~790 m al sur
    const enMedio = (latitude: -12.8665, longitude: -72.6919);
    final pickedUp = DateTime(2026, 11, 15, 12, 0);

    Order order({GeoPoint? real, DateTime? realAt}) => Order(
          id: 'QX-2001',
          businessName: 'Negocio',
          date: '15/11/2026',
          items: const [],
          total: 10,
          status: OrderStatus.enCamino,
          businessLocation: negocio,
          deliveryLocation: casa,
          courierLocation: real,
          courierLocationAt: realAt,
          history: const [
            (status: OrderStatus.listo, changedAt: '2026-11-15 11:55:00'),
            (status: OrderStatus.enCamino, changedAt: '2026-11-15 12:00:00'),
          ],
        );

    test('sin posición real usa la estimada', () {
      final position = DeliverySimulation.courierPosition(order(), pickedUp.add(const Duration(seconds: 30)))!;
      expect(position.isReal, isFalse);
      expect(position.position, DeliverySimulation.at(order(), pickedUp.add(const Duration(seconds: 30)))!.position);
    });

    test('con una posición real reciente la muestra y calcula lo que falta desde ahí', () {
      final now = pickedUp.add(const Duration(minutes: 1));
      final position = DeliverySimulation.courierPosition(order(real: enMedio, realAt: now), now)!;
      expect(position.isReal, isTrue);
      expect(position.position, enMedio);
      // ~395 m a 15 km/h ≈ 95 s.
      expect(position.remaining.inSeconds, inInclusiveRange(90, 100));
      expect(position.progress, closeTo(0.5, 0.02));
    });

    test('si la posición real es antigua vuelve a la estimada', () {
      final now = pickedUp.add(const Duration(minutes: 10));
      final old = now.subtract(const Duration(minutes: AppLimits.realPositionMaxAgeMinutes, seconds: 1));
      final recent = now.subtract(const Duration(minutes: AppLimits.realPositionMaxAgeMinutes));
      expect(DeliverySimulation.courierPosition(order(real: enMedio, realAt: old), now)!.isReal, isFalse);
      expect(DeliverySimulation.courierPosition(order(real: enMedio, realAt: recent), now)!.isReal, isTrue);
    });

    test('a menos de 30 m del punto de entrega, llegó', () {
      final now = pickedUp.add(const Duration(minutes: 1));
      final position = DeliverySimulation.courierPosition(
          order(real: (latitude: -12.86995, longitude: -72.6919), realAt: now), now)!;
      expect(position.progress, 1);
      expect(position.remaining, Duration.zero);
    });

    test('si no está en camino no hay repartidor en el mapa, aunque haya posición', () {
      final delivered = Order(
        id: 'QX-2002', businessName: 'Negocio', date: '15/11/2026', items: const [], total: 10,
        status: OrderStatus.entregado, deliveryLocation: casa, courierLocation: enMedio, courierLocationAt: pickedUp,
      );
      expect(DeliverySimulation.courierPosition(delivered, pickedUp), isNull);
    });
  });

  group('el panel del repartidor comparte su GPS', () {
    late AppState state;
    late FakeLocationBackend gps;

    setUp(() async {
      state = await openTestAppState();
      LocationService.backend = gps = FakeLocationBackend(); // con permiso
    });
    tearDown(() => state.database.close());

    /// Pedido del Usuario Demo al Fogón, listo y asignado a Carlos.
    Future<String> readyOrder() async {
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
      state.session.logout();
      final fogon = BusinessPanel(state.database, state.partners, ownerEmail: 'fogon@quillaexpress.test');
      await fogon.loadOrders();
      await fogon.changeOrderStatus(fogon.orders.firstWhere((o) => o.id == placed.order!.id), OrderStatus.listo);
      return placed.order!.id;
    }

    Future<Map<String, Object?>> courierColumns(String id) async => (await state.database.db.query(
          'orders',
          columns: ['courier_latitude', 'courier_longitude', 'courier_location_at'],
          where: 'id = ?',
          whereArgs: [int.parse(id.substring(3))],
        ))
            .single;

    /// Carlos ya lleva QX-1042 en camino (datos de ejemplo): se entrega para
    /// empezar sin nada en camino.
    Future<CourierPanel> carlosWithNothingOnTheWay() async {
      final carlos = CourierPanel(state.database, state.partners, courierEmail: 'carlos@quillaexpress.test');
      await carlos.loadOrders();
      for (final order in carlos.activeDeliveries) {
        expect(await carlos.markDelivered(order), isNull);
      }
      expect(carlos.isTracking, isFalse);
      return carlos;
    }

    test('al recoger empieza, guarda cada posición y al entregar se detiene', () async {
      final id = await readyOrder();
      final carlos = await carlosWithNothingOnTheWay();
      expect(gps.streamListeners, 0, reason: 'sin nada en camino no usa el GPS');

      expect(await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id)), isNull);
      expect(carlos.isTracking, isTrue);
      expect(gps.streamListeners, 1);

      gps.emit((latitude: -12.8645, longitude: -72.6925));
      await pumpEventQueue();
      final saved = await courierColumns(id);
      expect(saved['courier_latitude'], -12.8645);
      expect(saved['courier_longitude'], -72.6925);
      expect(saved['courier_location_at'], isNotNull);
      expect(carlos.lastPosition?.point, (latitude: -12.8645, longitude: -72.6925));

      expect(await carlos.markDelivered(carlos.activeDeliveries.single), isNull);
      expect(carlos.isTracking, isFalse);
      expect(gps.streamListeners, 0, reason: 'al entregar se cancela el stream');
      carlos.dispose();
    });

    test('al cerrar el panel (dispose) se cancela el GPS', () async {
      final id = await readyOrder();
      final carlos = await carlosWithNothingOnTheWay();
      await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id));
      expect(gps.streamListeners, 1);
      carlos.dispose();
      expect(gps.streamListeners, 0);
    });

    test('sin permiso no usa el GPS y el pedido queda sin posición real', () async {
      gps.permission = LocationPermission.denied;
      final id = await readyOrder();
      final carlos = await carlosWithNothingOnTheWay();
      await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id));
      expect(carlos.isTracking, isFalse);
      expect(gps.streamListeners, 0);
      expect((await courierColumns(id))['courier_latitude'], isNull);
      carlos.dispose();
    });

    test('si el GPS falla a mitad de camino, sigue sin cerrarse (posición estimada)', () async {
      final id = await readyOrder();
      final carlos = await carlosWithNothingOnTheWay();
      await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id));
      gps.throwError = PlatformException(code: 'ERROR');
      expect(LocationService.positionStream(), isNull, reason: 'el plugin que falla no lanza');
      carlos.dispose();
    });

    test('solo guarda la posición en los pedidos que lleva en camino', () async {
      final id = await readyOrder();
      final carlos = await carlosWithNothingOnTheWay();
      await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id));
      carlos.dispose();

      final dao = OrdersDao(state.database);
      expect(await dao.saveCourierLocation('carlos@quillaexpress.test', (latitude: -12.86, longitude: -72.69)), 1);
      expect(await dao.saveCourierLocation('fogon@quillaexpress.test', (latitude: -12.86, longitude: -72.69)), 0,
          reason: 'otra cuenta no toca pedidos ajenos');
      expect((await courierColumns('QX-1038'))['courier_latitude'], isNull, reason: 'el entregado no cambia');
    });

    testWidgets('mismo celular: el repartidor comparte su GPS y el cliente lo ve en tiempo real', (tester) async {
      // La base y el GPS falso van con tiempo real (runAsync), no con el
      // reloj falso de testWidgets.
      final id = (await tester.runAsync(() async {
        final id = await readyOrder();

        // 1. Inicia sesión el repartidor, lo recoge y el GPS informa su posición.
        await state.session.login('carlos@quillaexpress.test', 'demo123');
        final carlos = await carlosWithNothingOnTheWay();
        await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id));
        gps.emit((latitude: -12.8645, longitude: -72.6925));
        await pumpEventQueue();
        expect((await courierColumns(id))['courier_latitude'], -12.8645);
        // 2. Cierra sesión (se cierra su panel) y entra el cliente.
        carlos.dispose();
        state.session.logout();
        await state.session.login('demo@quillaexpress.test', 'demo123');
        return id;
      }))!;

      tester.view.physicalSize = const Size(500, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: id)));
      await tester.pumpAndSettle();

      expect(find.textContaining('Ubicación en tiempo real (GPS)'), findsOneWidget);
      expect(find.byTooltip('Carlos Demo'), findsOneWidget);
      expect(find.text('Posición estimada'), findsNothing);

      // Pasado el tiempo "reciente", vuelve a la posición estimada.
      await tester.runAsync(() => state.database.db.update('orders', {'courier_location_at': '2026-01-01 00:00:00'},
          where: 'id = ?', whereArgs: [int.parse(id.substring(3))]));
      await tester.tap(find.byTooltip('Actualizar estado'));
      await tester.pumpAndSettle();
      expect(find.text('Posición estimada'), findsOneWidget);
      expect(find.byTooltip('Carlos Demo'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
