// test/courier_panel_test.dart
//
// Panel del repartidor: recoge en el negocio los pedidos listos que le
// asignaron ("Recogido" → en camino) y los entrega ("Entregado").

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business_panel.dart';
import 'package:app_delivey/models/courier_panel.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/screens/courier_panel_screen.dart';
import 'package:app_delivey/screens/partner_status_screen.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;
  late CourierPanel carlos; // r1, aprobado; ya lleva QX-1042 y entregó QX-1038
  late BusinessPanel fogon;

  setUp(() async {
    state = await openTestAppState();
    carlos = CourierPanel(state.database, state.partners, courierEmail: 'carlos@quillaexpress.test');
    fogon = BusinessPanel(state.database, state.partners, ownerEmail: 'fogon@quillaexpress.test');
    await carlos.loadOrders();
  });
  tearDown(() => state.database.close());

  /// Pedido del Usuario Demo al Fogón, que el negocio marca "listo"
  /// (el repartidor se asigna solo).
  Future<String> readyOrder({PaymentMethod method = PaymentMethod.efectivo}) async {
    await state.session.login('demo@quillaexpress.test', 'demo123');
    final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
    state.cart.add(business.products.first, business, quantity: 2); // 36.00 + 4.00
    final placed = await state.session.placeOrder(
      cart: state.cart,
      address: 'Av. Ejemplo 100, Quillabamba',
      reference: 'Casa azul',
      method: method,
      cashGiven: method == PaymentMethod.efectivo ? 50 : null,
    );
    state.cart.clear();
    state.session.logout();

    await fogon.loadOrders();
    final order = fogon.orders.firstWhere((o) => o.id == placed.order!.id);
    expect(await fogon.changeOrderStatus(order, OrderStatus.listo), isNull);
    await carlos.loadOrders();
    return order.id;
  }

  Order byId(String id) =>
      [...carlos.toPickUp, ...carlos.activeDeliveries, ...carlos.history].firstWhere((o) => o.id == id);

  test('ve lo que tiene por recoger, en camino y su historial', () async {
    expect(carlos.isApproved, isTrue);
    expect(carlos.toPickUp, isEmpty);
    expect(carlos.activeDeliveries.map((order) => order.id), ['QX-1042']);
    expect(carlos.history.map((order) => order.id), ['QX-1038']);

    final delivery = carlos.activeDeliveries.single;
    expect(delivery.businessName, 'Restaurante El Fogón Quillabambino');
    expect(delivery.businessAddress, 'Jr. Espinar 245, Quillabamba');
    expect(delivery.customerName, 'Usuario Demo');

    final id = await readyOrder();
    expect(carlos.toPickUp.map((order) => order.id), [id]);
  });

  test('recoger y entregar: listo → en camino → entregado', () async {
    final id = await readyOrder();

    expect(await carlos.markDelivered(byId(id)), isNotNull, reason: 'primero hay que recogerlo');
    expect(await carlos.markPickedUp(byId(id)), isNull);
    expect(byId(id).status, OrderStatus.enCamino);
    expect(carlos.activeDeliveries.map((order) => order.id), contains(id));

    expect(await carlos.markDelivered(byId(id)), isNull);
    expect(byId(id).status, OrderStatus.entregado);
    expect(carlos.history.first.id, id);
    expect(byId(id).history.map((change) => change.status), [
      OrderStatus.enPreparacion,
      OrderStatus.listo,
      OrderStatus.enCamino,
      OrderStatus.entregado,
    ]);

    // El negocio y el cliente ven el nuevo estado.
    await fogon.loadOrders();
    expect(fogon.orders.firstWhere((o) => o.id == id).status, OrderStatus.entregado);
    await state.session.login('demo@quillaexpress.test', 'demo123');
    expect(state.session.currentUserOrders.firstWhere((o) => o.id == id).status, OrderStatus.entregado);
  });

  test('una vez recogido, el negocio ya no puede cancelarlo', () async {
    final id = await readyOrder();
    await carlos.markPickedUp(byId(id));
    await fogon.loadOrders();

    final error = await fogon.changeOrderStatus(fogon.orders.firstWhere((o) => o.id == id), OrderStatus.cancelado);
    expect(error, isNotNull);
  });

  test('en efectivo muestra cuánto cobrar; con Yape no cobra nada', () async {
    // Entrega el QX-1042 para tener lugar para dos pedidos (lleva 2 a la vez).
    expect(await carlos.markDelivered(carlos.activeDeliveries.single), isNull);
    final cash = await readyOrder();
    expect(CourierPanel.amountToCollect(byId(cash)), 40.00);
    expect(byId(cash).changeDue, 10.00);

    final yape = await readyOrder(method: PaymentMethod.yapePlin);
    expect(CourierPanel.amountToCollect(byId(yape)), isNull);
  });

  test('no puede marcar pedidos de otro repartidor', () async {
    await state.partners.approve('r2');
    final luis = CourierPanel(state.database, state.partners, courierEmail: 'repartidor@quillaexpress.test');
    await luis.loadOrders();
    expect(luis.activeDeliveries, isEmpty);

    // Intenta marcar QX-1042, que es de Carlos.
    expect(await luis.markDelivered(carlos.activeDeliveries.single), 'Este pedido ya no está en camino contigo');
    await carlos.loadOrders();
    expect(carlos.activeDeliveries.single.status, OrderStatus.enCamino);
  });

  test('un pedido cancelado antes de recogerlo pasa al historial', () async {
    final id = await readyOrder();
    await fogon.loadOrders();
    await fogon.changeOrderStatus(fogon.orders.firstWhere((o) => o.id == id), OrderStatus.cancelado);
    await carlos.loadOrders();

    expect(carlos.toPickUp, isEmpty);
    expect(byId(id).status, OrderStatus.cancelado);
    expect(await carlos.markPickedUp(byId(id)), isNotNull);
  });

  test('un repartidor pendiente o suspendido no usa el panel', () async {
    final luis = CourierPanel(state.database, state.partners, courierEmail: 'repartidor@quillaexpress.test');
    expect(luis.isApproved, isFalse); // pendiente

    await state.partners.suspend('r1');
    expect(carlos.isApproved, isFalse);
    expect(await carlos.markDelivered(carlos.activeDeliveries.single), 'Tu cuenta de repartidor no está activa');
  });

  group('pantallas', () {
    Future<void> openAs(WidgetTester tester, String email, String password, Widget screen) async {
      tester.view.physicalSize = const Size(500, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await state.session.login(email, password);
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => screen));
      await tester.pumpAndSettle();
    }

    Future<void> confirm(WidgetTester tester, String button, String answer) async {
      await tester.tap(find.text(button).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
    }

    testWidgets('"Mi solicitud" de un repartidor aprobado abre sus entregas', (tester) async {
      await openAs(tester, 'carlos@quillaexpress.test', 'demo123', const PartnerStatusScreen());
      await tester.tap(find.text('Ver mis entregas'));
      await tester.pumpAndSettle();
      expect(find.byType(CourierPanelScreen), findsOneWidget);

      await tester.tap(find.text('En camino'));
      await tester.pumpAndSettle();
      expect(find.text('Pedido QX-1042'), findsOneWidget);
      expect(find.text('Recoge en Restaurante El Fogón Quillabambino'), findsOneWidget);
      expect(find.text('Ya pagado (Yape / Plin). No cobres nada.'), findsOneWidget);
    });

    testWidgets('el botón "Disponible" se apaga y se prende desde el panel', (tester) async {
      await openAs(tester, 'carlos@quillaexpress.test', 'demo123', const CourierPanelScreen());
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text('Recibes pedidos nuevos. Llevas 1 de 2 a la vez.'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('No disponible'), findsOneWidget);
      expect(find.text('Ya no recibirás pedidos nuevos.'), findsOneWidget);
      expect(carlos.isAvailable, isFalse, reason: 'se guardó en la base');

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Disponible'), findsOneWidget);
    });

    testWidgets('un repartidor pendiente no ve el botón', (tester) async {
      await openAs(tester, 'repartidor@quillaexpress.test', 'repartidor123', const PartnerStatusScreen());
      expect(find.text('Ver mis entregas'), findsNothing);
    });

    testWidgets('un negocio no puede abrir el panel del repartidor', (tester) async {
      await openAs(tester, 'fogon@quillaexpress.test', 'demo123', const CourierPanelScreen());
      expect(find.text('Acceso restringido'), findsWidgets);
    });

    testWidgets('recoger y entregar desde la pantalla, con confirmación', (tester) async {
      final id = await readyOrder();
      await openAs(tester, 'carlos@quillaexpress.test', 'demo123', const CourierPanelScreen());

      // Por recoger
      expect(find.text('Pedido $id'), findsOneWidget);
      expect(find.text('Cobrar S/ 40.00 en efectivo · llevar vuelto S/ 10.00'), findsOneWidget);
      await confirm(tester, 'Marcar recogido', 'Sí, lo recogí');
      expect(find.text('Pedido $id recogido. Ahora va en camino.'), findsOneWidget);
      expect(find.text('Pedido $id'), findsNothing);

      // En camino
      await tester.tap(find.text('En camino'));
      await tester.pumpAndSettle();
      await confirm(tester, 'Marcar entregado', 'Sí, entregado'); // el más reciente primero
      // Las pruebas no tienen cámara (como en escritorio): se entrega sin foto.
      expect(find.text('Este equipo no tiene cámara'), findsOneWidget);
      await tester.tap(find.text('Entregar sin foto'));
      await tester.pumpAndSettle();
      expect(find.text('Pedido $id entregado sin foto. ¡Buen trabajo!'), findsOneWidget);

      // Historial: el pago se cuenta en pasado.
      await tester.tap(find.text('Historial'));
      await tester.pumpAndSettle();
      expect(find.text('Pedido $id'), findsOneWidget);
      expect(find.text('Cobrado S/ 40.00 en efectivo · vuelto S/ 10.00'), findsOneWidget);
    });
    testWidgets('el mapa muestra el negocio y, al recogerlo, cambia al cliente', (tester) async {
      final id = await readyOrder();
      await openAs(tester, 'carlos@quillaexpress.test', 'demo123', const CourierPanelScreen());

      // Por recoger: va al negocio; todavía no se muestra la casa del cliente.
      expect(find.text('Ve a recoger a Restaurante El Fogón Quillabambino'), findsOneWidget);
      expect(find.byTooltip('Restaurante El Fogón Quillabambino'), findsOneWidget);
      expect(find.byTooltip('Entregar a Usuario Demo'), findsNothing);

      await confirm(tester, 'Marcar recogido', 'Sí, lo recogí');
      await tester.tap(find.text('En camino'));
      await tester.pumpAndSettle();

      // En camino: el destino es la casa del cliente y él aparece en el mapa.
      expect(find.textContaining('Ve a entregar · faltan ~'), findsOneWidget);
      expect(find.byTooltip('Entregar a Usuario Demo'), findsWidgets);
      expect(find.byTooltip('Tú'), findsWidgets);
      // QX-1042 salió hace días: ya llegó al punto de entrega.
      expect(find.text('Llegaste al punto de entrega'), findsOneWidget);
      expect(find.text('Pedido $id'), findsOneWidget);
    });
  });
}
