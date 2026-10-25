// test/checkout_guard_test.dart
//
// Guardia de pago: sin sesión, "Continuar con el pago" pide iniciar sesión
// y, al hacerlo, lleva directo al checkout sin perder el carrito.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/data/mock_data.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/cart.dart';
import 'package:app_delivey/screens/business_panel_screen.dart';
import 'package:app_delivey/screens/checkout_screen.dart';
import 'package:app_delivey/screens/home_screen.dart';
import 'package:app_delivey/screens/login_screen.dart';
import 'package:app_delivey/widgets/cart_scope.dart';
import 'package:app_delivey/widgets/session_scope.dart';

import 'helpers/test_database.dart';

void main() {
  late Cart cart;

  /// Abre la app, agrega 2 productos y abre el carrito.
  Future<void> openCartWithProducts(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(QuillaExpressApp(state: await openTestAppState()));
    final fogon = MockData.businesses[0];
    cart = CartScope.read(tester.element(find.byType(Scaffold)));
    cart.add(fogon.products[0], fogon, quantity: 2);

    await tester.tap(find.byTooltip('Carrito'));
    await tester.pumpAndSettle();
  }

  Future<void> tapButton(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('sin sesión, pide iniciar sesión y luego va al checkout', (tester) async {
    await openCartWithProducts(tester);

    await tapButton(tester, 'Continuar con el pago');
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Inicia sesión para continuar con tu pedido'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'demo@quillaexpress.test');
    await tester.enterText(find.byType(TextFormField).at(1), 'demo123');
    await tapButton(tester, 'Ingresar');

    expect(find.byType(CheckoutScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(cart.totalQuantity, 2);
  });

  testWidgets('si vuelve atrás sin iniciar sesión, no llega al checkout', (tester) async {
    await openCartWithProducts(tester);

    await tapButton(tester, 'Continuar con el pago');
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(CheckoutScreen), findsNothing);
    expect(find.text('Continuar con el pago'), findsOneWidget);
    expect(cart.totalQuantity, 2);
  });

  testWidgets('registrarse desde el login también lleva al checkout', (tester) async {
    await openCartWithProducts(tester);

    await tapButton(tester, 'Continuar con el pago');
    await tapButton(tester, '¿No tienes cuenta? Regístrate');

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Ana Quispe');
    await tester.enterText(fields.at(1), '900000001');
    await tester.enterText(fields.at(2), 'ana@correo.pe');
    await tester.enterText(fields.at(3), 'secreto1');
    await tester.enterText(fields.at(4), 'secreto1');
    await tapButton(tester, 'Crear cuenta');

    expect(find.byType(CheckoutScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(cart.totalQuantity, 2);
  });

  testWidgets('con sesión iniciada, va directo al checkout', (tester) async {
    await openCartWithProducts(tester);
    await SessionScope.read(tester.element(find.byType(Scaffold).last))
        .login('demo@quillaexpress.test', 'demo123');

    await tapButton(tester, 'Continuar con el pago');

    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(CheckoutScreen), findsOneWidget);
  });

  group('solo los clientes compran', () {
    testWidgets('con una cuenta de negocio: avisa, va a su panel y el carrito no se pierde', (tester) async {
      await openCartWithProducts(tester);
      await tapButton(tester, 'Continuar con el pago');
      await tester.enterText(find.byType(TextFormField).at(0), 'fogon@quillaexpress.test');
      await tester.enterText(find.byType(TextFormField).at(1), 'demo123');
      await tapButton(tester, 'Ingresar');

      expect(find.text('Esta es una cuenta de negocio. Para comprar, usa una cuenta de cliente.'), findsOneWidget);
      expect(find.byType(CheckoutScreen), findsNothing);
      expect(find.byType(BusinessPanelScreen), findsOneWidget);
      expect(cart.totalQuantity, 2);

      // Al cerrar sesión, la tienda sigue con el carrito para un cliente.
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(cart.totalQuantity, 2);
    });

    testWidgets('la pantalla de pago está protegida por rol', (tester) async {
      await openCartWithProducts(tester);
      final context = tester.element(find.byType(Scaffold).last);
      await SessionScope.read(context).login('carlos@quillaexpress.test', 'demo123');
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => const CheckoutScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Acceso restringido'), findsWidgets);
    });
  });
}
