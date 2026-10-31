// test/business_panel_test.dart
//
// Panel del negocio: productos (agregar, editar, borrar) y pedidos recibidos
// (en camino con repartidor automático, entregado, cancelado), en la base.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business_panel.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/screens/business_panel_screen.dart';
import 'package:app_delivey/screens/partner_status_screen.dart';
import 'package:app_delivey/screens/product_form_screen.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;
  late BusinessPanel fogon; // dueño de b1 (aprobado)

  const draft = (
    name: 'Inchicapi de Gallina',
    description: 'Sopa de gallina con maní y yuca.',
    price: 15.50,
    maxPerOrder: 4,
  );

  setUp(() async {
    state = await openTestAppState();
    fogon = BusinessPanel(state.database, state.partners, ownerEmail: 'fogon@quillaexpress.test');
    await fogon.loadOrders();
  });
  tearDown(() => state.database.close());

  /// Hace un pedido del Usuario Demo al Fogón y devuelve su número.
  Future<String> placeDemoOrder() async {
    await state.session.login('demo@quillaexpress.test', 'demo123');
    final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
    state.cart.add(business.products.first, business, quantity: 2);
    final result = await state.session.placeOrder(
      cart: state.cart,
      address: 'Av. Ejemplo 100, Quillabamba',
      reference: 'Casa azul',
      method: PaymentMethod.yapePlin,
    );
    state.cart.clear();
    state.session.logout();
    await fogon.loadOrders();
    return result.order!.id;
  }

  Order orderById(String id) => fogon.orders.firstWhere((order) => order.id == id);

  group('productos', () {
    test('el panel muestra los productos de su negocio', () {
      expect(fogon.isApproved, isTrue);
      expect(fogon.business!.name, 'Restaurante El Fogón Quillabambino');
      expect(fogon.products.map((product) => product.id), ['p1', 'p2', 'p3', 'p11', 'p12']);
    });

    test('agregar un producto lo guarda y aparece en el Home', () async {
      expect(await fogon.addProduct(draft), isNull);

      final added = fogon.products.last;
      expect(added.name, 'Inchicapi de Gallina');
      expect(added.price, 15.50);
      expect(added.maxPerOrder, 4);
      expect(added.imageUrl, isNull);
      final inHome = state.partners.approvedBusinesses.first.products;
      expect(inHome.map((product) => product.name), contains('Inchicapi de Gallina'));
    });

    test('editar cambia nombre, precio y máximo', () async {
      expect(
        await fogon.updateProduct('p1', (name: 'Chicharrón Especial', description: 'Con doble yuca.', price: 20.00, maxPerOrder: 2)),
        isNull,
      );
      final edited = fogon.products.first;
      expect(edited.name, 'Chicharrón Especial');
      expect(edited.price, 20.00);
      expect(edited.maxPerOrder, 2);
    });

    test('borrar un producto conserva el historial de los pedidos', () async {
      expect(await fogon.deleteProduct('p1'), isNull);
      expect(fogon.products.map((product) => product.id), isNot(contains('p1')));

      // QX-1042 tenía 2 chicharrones: el pedido sigue diciendo lo mismo.
      expect(orderById('QX-1042').items, contains('2 x Chicharrón de Cerdo'));
    });

    test('validaciones: nombre, precio y máximo de 1 a 10', () async {
      expect(await fogon.addProduct((name: ' ', description: 'x', price: 5, maxPerOrder: 2)), isNotNull);
      expect(await fogon.addProduct((name: 'Agua', description: 'x', price: 0, maxPerOrder: 2)), isNotNull);
      expect(await fogon.addProduct((name: 'Agua', description: 'x', price: 2, maxPerOrder: 11)), isNotNull);
      expect(fogon.products.length, 5);
    });

    test('un nombre repetido en el mismo negocio tiene un mensaje claro', () async {
      final error = await fogon.addProduct(
        (name: 'Chicharrón de Cerdo', description: 'Otro', price: 10, maxPerOrder: 2),
      );
      expect(error, 'Ya tienes un producto con ese nombre');
    });

    test('un negocio no puede tocar productos de otro', () async {
      // p4 es el Pan de Yuca de la Panadería.
      expect(await fogon.deleteProduct('p4'), 'No se encontró el producto');
      expect(await fogon.updateProduct('p4', draft), 'No se encontró el producto');
      final panaderia = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b2');
      expect(panaderia.products.first.name, 'Pan de Yuca');
    });

    test('un negocio pendiente no usa el panel', () async {
      final pending = BusinessPanel(state.database, state.partners, ownerEmail: 'negocio@quillaexpress.test');
      expect(pending.isApproved, isFalse);
      expect(await pending.addProduct(draft), 'Tu negocio no está activo');
    });
  });

  group('pedidos', () {
    test('ve solo los pedidos de su negocio, con el nombre del cliente', () {
      expect(fogon.orders.map((order) => order.id), ['QX-1042']);
      expect(fogon.orders.single.customerName, 'Usuario Demo');
      expect(fogon.orders.single.courierName, 'Carlos Demo');
    });

    test('"listo" asigna automáticamente un repartidor aprobado', () async {
      final id = await placeDemoOrder();
      expect(orderById(id).status, OrderStatus.enPreparacion);
      expect(orderById(id).courierName, isNull);

      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.listo), isNull);
      expect(orderById(id).status, OrderStatus.listo);
      expect(orderById(id).courierName, 'Carlos Demo');

      // "Recogido" (en camino) y "Entregado" los marca solo el repartidor.
      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.enCamino), isNotNull);
      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.entregado), isNotNull);
      expect(orderById(id).status, OrderStatus.listo);
      expect(BusinessPanel.nextStatuses(OrderStatus.listo), [OrderStatus.cancelado]);
      expect(BusinessPanel.nextStatuses(OrderStatus.enCamino), isEmpty);
    });

    test('elige al repartidor aprobado con menos pedidos pendientes', () async {
      // Luis (r2) se aprueba: Carlos ya lleva QX-1042, así que le toca a Luis.
      await state.partners.approve('r2');
      final id = await placeDemoOrder();

      await fogon.changeOrderStatus(orderById(id), OrderStatus.listo);
      expect(orderById(id).courierName, 'Luis Demo');
    });

    test('sin repartidores aprobados el pedido listo espera en cola', () async {
      final id = await placeDemoOrder();
      await state.partners.suspend('r1');

      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.listo), isNull);
      expect(orderById(id).status, OrderStatus.listo);
      expect(orderById(id).isWaitingForCourier, isTrue);

      // Al reactivarlo, se le asigna el pedido en cola.
      await state.partners.reactivate('r1');
      await fogon.loadOrders();
      expect(orderById(id).courierName, 'Carlos Demo');
    });

    test('se puede cancelar antes de que lo recojan, no después', () async {
      final id = await placeDemoOrder();
      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.listo), isNull);
      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.cancelado), isNull);
      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.listo), isNotNull);

      // QX-1042 ya va en camino: no se puede cancelar.
      expect(await fogon.changeOrderStatus(orderById('QX-1042'), OrderStatus.cancelado), isNotNull);
      expect(BusinessPanel.nextStatuses(OrderStatus.entregado), isEmpty);
      expect(BusinessPanel.nextStatuses(OrderStatus.cancelado), isEmpty);
    });

    test('el cliente ve el nuevo estado al volver a entrar', () async {
      final id = await placeDemoOrder();
      await fogon.changeOrderStatus(orderById(id), OrderStatus.listo);

      await state.session.login('demo@quillaexpress.test', 'demo123');
      final order = state.session.currentUserOrders.firstWhere((order) => order.id == id);
      expect(order.status, OrderStatus.listo);
    });

    test('pedidos por preparar: solo los que están en preparación', () async {
      final id = await placeDemoOrder();
      expect(fogon.activeOrders.map((order) => order.id), [id]);
    });

    test('cada cambio queda en el historial con su hora', () async {
      final id = await placeDemoOrder();
      await fogon.changeOrderStatus(orderById(id), OrderStatus.listo);
      expect(orderById(id).history.map((change) => change.status), [OrderStatus.enPreparacion, OrderStatus.listo]);

      // El pedido de ejemplo trae su línea de tiempo completa.
      final sample = orderById('QX-1042');
      expect(sample.history.map((change) => change.status),
          [OrderStatus.enPreparacion, OrderStatus.listo, OrderStatus.enCamino]);
      expect(sample.history.map((change) => change.changedAt),
          ['2026-10-03 12:00:00', '2026-10-03 12:15:00', '2026-10-03 12:25:00']);
    });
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

    testWidgets('"Mi negocio" de un negocio aprobado abre el panel', (tester) async {
      await openAs(tester, 'fogon@quillaexpress.test', 'demo123', const PartnerStatusScreen());
      expect(find.text('¡Solicitud aprobada!'), findsOneWidget);

      await tester.tap(find.text('Abrir panel del negocio'));
      await tester.pumpAndSettle();
      expect(find.byType(BusinessPanelScreen), findsOneWidget);
      // Empieza en el Resumen.
      expect(find.text('Pedidos ahora'), findsOneWidget);
      expect(find.text('Todo al día: no hay pedidos por preparar'), findsOneWidget);
      expect(find.text('5 productos en tu catálogo'), findsOneWidget);
    });

    testWidgets('el Resumen lleva a los pedidos por preparar', (tester) async {
      final id = await placeDemoOrder();
      await openAs(tester, 'fogon@quillaexpress.test', 'demo123', const BusinessPanelScreen());
      expect(find.text('Tienes 1 pedido por preparar'), findsOneWidget);

      await tester.tap(find.text('Ver'));
      await tester.pumpAndSettle();
      expect(find.text('Por preparar (1)'), findsOneWidget);
      expect(find.text('Pedido $id'), findsOneWidget);
      expect(find.text('Pedido QX-1042'), findsNothing, reason: 'está en "En camino"');

      await tester.ensureVisible(find.text('En camino (1)')); // la fila de filtros se desplaza
      await tester.tap(find.text('En camino (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Pedido QX-1042'), findsOneWidget);
    });

    testWidgets('un negocio pendiente no ve el botón del panel', (tester) async {
      await openAs(tester, 'negocio@quillaexpress.test', 'negocio123', const PartnerStatusScreen());
      expect(find.text('Abrir panel del negocio'), findsNothing);
    });

    testWidgets('un cliente no puede abrir el panel', (tester) async {
      await openAs(tester, 'demo@quillaexpress.test', 'demo123', const BusinessPanelScreen());
      expect(find.text('Acceso restringido'), findsWidgets);
    });

    testWidgets('agregar un producto desde el formulario', (tester) async {
      await openAs(tester, 'fogon@quillaexpress.test', 'demo123', const BusinessPanelScreen());
      await tester.tap(find.text('Productos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar producto'));
      await tester.pumpAndSettle();

      // Sin datos, el formulario no se envía.
      await tester.tap(find.widgetWithText(ElevatedButton, 'Agregar producto'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe el nombre del producto'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Nombre del producto'), 'Inchicapi de Gallina');
      await tester.enterText(find.widgetWithText(TextFormField, 'Descripción'), 'Sopa de gallina con maní.');
      await tester.enterText(find.widgetWithText(TextFormField, 'Precio'), '15,50');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Agregar producto'));
      await tester.pumpAndSettle();

      expect(find.byType(ProductFormScreen), findsNothing);
      expect(find.text('Inchicapi de Gallina'), findsOneWidget);
      expect(find.text('S/ 15.50 · máx. 5 por pedido'), findsOneWidget);
    });

    testWidgets('un nombre repetido muestra el error en el formulario', (tester) async {
      await openAs(tester, 'fogon@quillaexpress.test', 'demo123', const BusinessPanelScreen());
      await tester.tap(find.text('Productos'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Editar Sopa de Chayo'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, 'Nombre del producto'), 'Chicharrón de Cerdo');
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();

      expect(find.text('Ya tienes un producto con ese nombre'), findsOneWidget);
      expect(find.byType(ProductFormScreen), findsOneWidget);
    });

    testWidgets('borrar un producto pide confirmación', (tester) async {
      await openAs(tester, 'fogon@quillaexpress.test', 'demo123', const BusinessPanelScreen());
      await tester.tap(find.text('Productos'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Borrar Sopa de Chayo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Borrar'));
      await tester.pumpAndSettle();

      expect(find.text('Sopa de Chayo fue borrado.'), findsOneWidget);
      expect(find.byTooltip('Borrar Sopa de Chayo'), findsNothing);
    });

    testWidgets('"Pedido listo" asigna repartidor y lo muestra', (tester) async {
      final id = await placeDemoOrder();
      await openAs(tester, 'fogon@quillaexpress.test', 'demo123', const BusinessPanelScreen());
      await tester.tap(find.text('Pedidos'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pedido listo'));
      await tester.pumpAndSettle();
      expect(find.text('Pedido $id listo. Carlos Demo pasará a recogerlo.'), findsOneWidget);
      expect(find.text('Pedido $id'), findsNothing, reason: 'ya no está por preparar');

      await tester.tap(find.text('Esperando repartidor (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Repartidor: Carlos Demo (pasará a recogerlo)'), findsOneWidget);
      expect(find.text('Marcar entregado'), findsNothing);
    });
  });
}
