// test/home_businesses_test.dart
//
// Qué negocios aparecen en el Home según el estado de su solicitud, y que
// el carrito no se rompe si un negocio se suspende.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/cart.dart';
import 'package:app_delivey/models/partner_repository.dart';
import 'package:app_delivey/screens/favorites_screen.dart';
import 'package:app_delivey/screens/orders_screen.dart';
import 'package:app_delivey/widgets/cart_scope.dart';
import 'package:app_delivey/widgets/partner_scope.dart';
import 'package:app_delivey/widgets/session_scope.dart';

import 'helpers/test_database.dart';

void main() {
  const fogon = 'Restaurante El Fogón Quillabambino'; // b1, aprobado
  const juguera = 'Juguería La Cocona Feliz'; // b5, pendiente y sin productos

  late PartnerRepository repository;
  late Cart cart;

  Future<void> openHome(WidgetTester tester) async {
    // Pantalla alta para que todas las tarjetas estén construidas.
    tester.view.physicalSize = const Size(500, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(QuillaExpressApp(state: await openTestAppState()));
    final context = tester.element(find.byType(Scaffold));
    repository = PartnerScope.read(context);
    cart = CartScope.read(context);
  }

  testWidgets('el Home muestra solo los negocios aprobados', (tester) async {
    await openHome(tester);

    expect(find.text(fogon), findsOneWidget);
    expect(find.text('Panadería Selva Dorada'), findsOneWidget);
    expect(find.text('Frutería La Quillabambina'), findsOneWidget);
    expect(find.text('Farmacia San Martín'), findsOneWidget);
    expect(find.text(juguera), findsNothing); // pendiente
  });

  testWidgets('un rechazado tampoco aparece', (tester) async {
    await openHome(tester);
    await repository.reject('b5', 'Datos incompletos');
    await tester.pumpAndSettle();

    expect(find.text(juguera), findsNothing);
  });

  testWidgets('al aprobarlo aparece; sin productos dice "Pronto agregará sus productos"', (tester) async {
    await openHome(tester);
    await repository.approve('b5');
    await tester.pumpAndSettle();

    expect(find.text(juguera), findsOneWidget);
    expect(find.text('Pronto agregará sus productos'), findsOneWidget);
    expect(find.text('Nuevo'), findsOneWidget); // sin calificación todavía
  });

  testWidgets('al suspenderlo desaparece y al reactivarlo vuelve', (tester) async {
    await openHome(tester);

    await repository.suspend('b1');
    await tester.pumpAndSettle();
    expect(find.text(fogon), findsNothing);

    await repository.reactivate('b1');
    await tester.pumpAndSettle();
    expect(find.text(fogon), findsOneWidget);
  });

  testWidgets('un suspendido sale de Favoritos', (tester) async {
    await openHome(tester);
    // Los favoritos de ejemplo (b1 y b3) son del Usuario Demo.
    await SessionScope.read(tester.element(find.byType(Scaffold)))
        .login('demo@quillaexpress.test', 'demo123');
    await repository.suspend('b1');
    Navigator.of(tester.element(find.byType(Scaffold)))
        .push(MaterialPageRoute(builder: (_) => const FavoritesScreen()));
    await tester.pumpAndSettle();

    expect(find.text(fogon), findsNothing);
    expect(find.text('Frutería La Quillabambina'), findsOneWidget);
  });

  testWidgets('carrito con un negocio suspendido: no se rompe y bloquea el pago', (tester) async {
    await openHome(tester);
    final business = repository.approvedBusinesses.firstWhere((b) => b.id == 'b1');
    cart.add(business.products[0], business, quantity: 2);

    await repository.suspend('b1');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Carrito'));
    await tester.pumpAndSettle();

    // El producto sigue en el carrito, con aviso, y el pago está bloqueado.
    expect(find.text('Chicharrón de Cerdo'), findsOneWidget);
    expect(find.textContaining('Negocio no disponible por ahora'), findsOneWidget);
    final payButton = tester.widget<ElevatedButton>(
      find.ancestor(of: find.text('Continuar con el pago'), matching: find.byType(ElevatedButton)),
    );
    expect(payButton.onPressed, isNull);

    // Al quitarlo, el carrito queda vacío y sin errores.
    await tester.tap(find.byTooltip('Eliminar'));
    await tester.pumpAndSettle();
    expect(cart.isEmpty, isTrue);
    expect(find.text('Tu carrito está vacío'), findsOneWidget);
  });

  testWidgets('los pedidos existentes no cambian si el negocio se suspende', (tester) async {
    await openHome(tester);
    // Los pedidos de ejemplo son del Usuario Demo.
    await SessionScope.read(tester.element(find.byType(Scaffold)))
        .login('demo@quillaexpress.test', 'demo123');
    await repository.suspend('b1');
    Navigator.of(tester.element(find.byType(Scaffold)))
        .push(MaterialPageRoute(builder: (_) => const OrdersScreen()));
    await tester.pumpAndSettle();

    // El pedido de ejemplo QX-1042 es del Fogón y se sigue viendo.
    expect(find.text('Pedido QX-1042'), findsOneWidget);
    expect(find.text(fogon), findsOneWidget);
  });

  group('buscador y categorías', () {
    Future<void> search(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
    }

    testWidgets('busca por producto, sin tildes, y muestra ese producto en la tarjeta', (tester) async {
      await openHome(tester);
      await search(tester, 'paracetamol');

      expect(find.text('Farmacia San Martín'), findsOneWidget);
      expect(find.text('Paracetamol 500mg (caja)'), findsOneWidget);
      expect(find.text(fogon), findsNothing);
      expect(find.text('Resultados (1)'), findsOneWidget);

      await search(tester, 'panaderia'); // sin tilde
      expect(find.text('Panadería Selva Dorada'), findsOneWidget);
    });

    testWidgets('sin resultados ofrece ver todos los negocios', (tester) async {
      await openHome(tester);
      await search(tester, 'pizza hawaiana');

      expect(find.text('No encontramos "pizza hawaiana".'), findsOneWidget);
      await tester.tap(find.text('Ver todos los negocios'));
      await tester.pumpAndSettle();
      expect(find.text(fogon), findsOneWidget);
      expect(find.text('Negocios en Quillabamba'), findsOneWidget);
    });

    testWidgets('filtra por categoría', (tester) async {
      await openHome(tester);
      // La fila de categorías se desliza: primero se lleva "Farmacia" a la vista.
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Farmacia'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Farmacia'));
      await tester.pumpAndSettle();

      expect(find.text('Farmacia San Martín'), findsOneWidget);
      expect(find.text(fogon), findsNothing);

      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Todas'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Todas'));
      await tester.pumpAndSettle();
      expect(find.text(fogon), findsOneWidget);
    });

    testWidgets('con sesión saluda por el nombre y usa la dirección del último pedido', (tester) async {
      await openHome(tester);
      await SessionScope.read(tester.element(find.byType(Scaffold))).login('demo@quillaexpress.test', 'demo123');
      await tester.pumpAndSettle();

      expect(find.text('¿Qué pedimos hoy, Usuario?'), findsOneWidget);
      expect(find.text('Entregar en Jr. Espinar 312, Quillabamba'), findsOneWidget);
    });
  });

  group('secciones del Inicio', () {
    testWidgets('con un pedido en curso muestra el aviso con "Seguir"', (tester) async {
      await openHome(tester);
      expect(find.textContaining('Pedido QX-1042'), findsNothing, reason: 'sin sesión no hay pedido');

      await SessionScope.read(tester.element(find.byType(Scaffold))).login('demo@quillaexpress.test', 'demo123');
      await tester.pumpAndSettle();
      expect(find.text('Pedido QX-1042 · En camino'), findsOneWidget);
      expect(find.text('Carlos Demo lo lleva a tu dirección.'), findsOneWidget);
      expect(find.text('Seguir'), findsOneWidget);
    });

    testWidgets('"Lo más pedido" ordena por unidades vendidas y los banners son reales', (tester) async {
      await openHome(tester);
      await tester.pumpAndSettle();

      expect(find.text('Lo más pedido'), findsOneWidget);
      expect(find.text('6 vendidos'), findsOneWidget); // Pan de Yuca (QX-1038)
      expect(find.text('#1'), findsOneWidget);
      expect(find.text('Envío desde S/ 3.00'), findsOneWidget);
      expect(find.text('Llega desde 15 min'), findsOneWidget);

      // Al buscar, solo se muestran los resultados.
      await tester.enterText(find.byType(TextField), 'pan');
      await tester.pumpAndSettle();
      expect(find.text('Lo más pedido'), findsNothing);
    });
  });
}
