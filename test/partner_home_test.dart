// test/partner_home_test.dart
//
// Cada rol tiene su propia pantalla de inicio (RoleHome): el cliente la
// tienda, el admin su panel, el negocio y el repartidor su panel si están
// aprobados (si no, su solicitud). Desde un panel no hay "atrás" a la tienda.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/admin_panel_screen.dart';
import 'package:app_delivey/screens/business_panel_screen.dart';
import 'package:app_delivey/screens/courier_panel_screen.dart';
import 'package:app_delivey/screens/home_screen.dart';
import 'package:app_delivey/screens/partner_status_screen.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;

  Future<void> openApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    state = await openTestAppState();
    await tester.pumpWidget(QuillaExpressApp(state: state));
  }

  /// Inicia sesión desde el botón "Iniciar Sesión" del AppBar, como un usuario.
  Future<void> loginFromAppBar(WidgetTester tester, String email, String password) async {
    await tester.tap(find.text('Iniciar Sesión'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Correo electrónico'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Contraseña'), password);
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
  }

  /// true si la pantalla visible es la primera (no hay "atrás").
  bool isRoot(WidgetTester tester, Type screen) {
    final context = tester.element(find.byType(screen));
    return !Navigator.of(context).canPop();
  }

  group('al iniciar sesión, cada rol llega a su inicio', () {
    testWidgets('un negocio aprobado: su panel, sin "atrás" a la tienda', (tester) async {
      await openApp(tester);
      await loginFromAppBar(tester, 'fogon@quillaexpress.test', 'demo123');

      expect(find.byType(BusinessPanelScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      expect(isRoot(tester, BusinessPanelScreen), isTrue);
      expect(find.byType(BackButton), findsNothing);
    });

    testWidgets('un repartidor aprobado: sus entregas', (tester) async {
      await openApp(tester);
      await loginFromAppBar(tester, 'carlos@quillaexpress.test', 'demo123');
      expect(find.byType(CourierPanelScreen), findsOneWidget);
      expect(isRoot(tester, CourierPanelScreen), isTrue);
    });

    testWidgets('el super admin: su panel', (tester) async {
      await openApp(tester);
      await loginFromAppBar(tester, 'admin@quillaexpress.test', 'admin123');
      expect(find.byType(AdminPanelScreen), findsOneWidget);
      expect(isRoot(tester, AdminPanelScreen), isTrue);
    });

    testWidgets('un negocio pendiente: el estado de su solicitud', (tester) async {
      await openApp(tester);
      await loginFromAppBar(tester, 'negocio@quillaexpress.test', 'negocio123');
      expect(find.byType(PartnerStatusScreen), findsOneWidget);
      expect(find.text('Solicitud en revisión'), findsOneWidget);
      expect(isRoot(tester, PartnerStatusScreen), isTrue);
    });

    testWidgets('un cliente sigue en la tienda', (tester) async {
      await openApp(tester);
      await loginFromAppBar(tester, 'demo@quillaexpress.test', 'demo123');
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  group('el inicio cambia solo', () {
    testWidgets('si el admin suspende al negocio, pasa a "Cuenta suspendida"', (tester) async {
      await openApp(tester);
      await state.session.login('fogon@quillaexpress.test', 'demo123');
      await tester.pumpAndSettle();
      expect(find.byType(BusinessPanelScreen), findsOneWidget);

      await state.partners.suspend('b1');
      await tester.pumpAndSettle();
      expect(find.byType(PartnerStatusScreen), findsOneWidget);
      expect(find.text('Cuenta suspendida'), findsOneWidget);
    });

    testWidgets('si el admin aprueba al repartidor, pasa a sus entregas', (tester) async {
      await openApp(tester);
      await state.session.login('repartidor@quillaexpress.test', 'repartidor123');
      await tester.pumpAndSettle();
      expect(find.byType(PartnerStatusScreen), findsOneWidget);

      await state.partners.approve('r2');
      await tester.pumpAndSettle();
      expect(find.byType(CourierPanelScreen), findsOneWidget);
    });
  });

  group('menú de cuenta', () {
    Future<void> openAccountMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
    }

    testWidgets('cerrar sesión desde el panel vuelve a la tienda', (tester) async {
      await openApp(tester);
      await state.session.login('fogon@quillaexpress.test', 'demo123');
      await tester.pumpAndSettle();

      await openAccountMenu(tester);
      expect(find.text('Jorge Demo'), findsOneWidget);
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Iniciar Sesión'), findsOneWidget);
      expect(state.session.isLoggedIn, isFalse);
    });

    testWidgets('restablecer los datos desde el panel cierra la sesión: "atrás" va a la tienda', (tester) async {
      await openApp(tester);
      await state.session.login('fogon@quillaexpress.test', 'demo123');
      await tester.pumpAndSettle();

      await openAccountMenu(tester);
      await tester.tap(find.text('Acerca de'));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Versión 1.0.0'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restablecer'));
      await tester.pumpAndSettle();
      expect(state.session.isLoggedIn, isFalse);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(BusinessPanelScreen), findsNothing);
    });

    testWidgets('"Acerca de" se abre desde el menú y vuelve al panel', (tester) async {
      await openApp(tester);
      await state.session.login('carlos@quillaexpress.test', 'demo123');
      await tester.pumpAndSettle();

      await openAccountMenu(tester);
      await tester.tap(find.text('Acerca de'));
      await tester.pumpAndSettle();
      expect(find.text('Versión 1.0.0'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(CourierPanelScreen), findsOneWidget);
    });
  });

  testWidgets('"Datos de mi solicitud" se abre encima del panel y "atrás" vuelve a él', (tester) async {
    await openApp(tester);
    await state.session.login('fogon@quillaexpress.test', 'demo123');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Datos de mi solicitud'));
    await tester.pumpAndSettle();
    expect(find.text('Datos de tu solicitud'), findsOneWidget);
    expect(find.text('Abrir panel del negocio'), findsNothing);
    expect(find.byTooltip('Mi cuenta'), findsNothing, reason: 'aquí hay "atrás", no menú de cuenta');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(BusinessPanelScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });
}
