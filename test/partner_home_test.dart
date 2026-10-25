// test/partner_home_test.dart
//
// A dónde llega un negocio o repartidor: si ya fue aprobado, directo a su
// panel; si no (pendiente, rechazado o suspendido), al estado de su solicitud.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/business_panel_screen.dart';
import 'package:app_delivey/screens/courier_panel_screen.dart';
import 'package:app_delivey/screens/partner_status_screen.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;

  Future<void> openHome(WidgetTester tester) async {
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

  group('al iniciar sesión', () {
    testWidgets('un negocio aprobado llega directo a su panel', (tester) async {
      await openHome(tester);
      await loginFromAppBar(tester, 'fogon@quillaexpress.test', 'demo123');
      expect(find.byType(BusinessPanelScreen), findsOneWidget);
      expect(find.byType(PartnerStatusScreen), findsNothing);
    });

    testWidgets('un repartidor aprobado llega directo a sus entregas', (tester) async {
      await openHome(tester);
      await loginFromAppBar(tester, 'carlos@quillaexpress.test', 'demo123');
      expect(find.byType(CourierPanelScreen), findsOneWidget);
    });

    testWidgets('un negocio pendiente ve el estado de su solicitud', (tester) async {
      await openHome(tester);
      await loginFromAppBar(tester, 'negocio@quillaexpress.test', 'negocio123');
      expect(find.byType(PartnerStatusScreen), findsOneWidget);
      expect(find.text('Solicitud en revisión'), findsOneWidget);
    });

    testWidgets('un negocio suspendido ve el estado de su solicitud', (tester) async {
      await openHome(tester);
      await state.partners.suspend('b1');
      await loginFromAppBar(tester, 'fogon@quillaexpress.test', 'demo123');
      expect(find.byType(PartnerStatusScreen), findsOneWidget);
      expect(find.text('Cuenta suspendida'), findsOneWidget);
    });
  });

  group('menús', () {
    Future<void> openDrawer(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
    }

    testWidgets('el menú lateral dice "Mi negocio" y abre el panel si está aprobado', (tester) async {
      await openHome(tester);
      await state.session.login('fogon@quillaexpress.test', 'demo123');
      await tester.pump();
      await openDrawer(tester);

      expect(find.text('Mi solicitud'), findsNothing);
      await tester.tap(find.text('Mi negocio'));
      await tester.pumpAndSettle();
      expect(find.byType(BusinessPanelScreen), findsOneWidget);
    });

    testWidgets('el menú lateral dice "Mi solicitud" mientras está pendiente', (tester) async {
      await openHome(tester);
      await state.session.login('repartidor@quillaexpress.test', 'repartidor123');
      await tester.pump();
      await openDrawer(tester);

      expect(find.text('Mis entregas'), findsNothing);
      await tester.tap(find.text('Mi solicitud'));
      await tester.pumpAndSettle();
      expect(find.byType(PartnerStatusScreen), findsOneWidget);
    });

    testWidgets('al aprobarlo, el menú pasa de "Mi solicitud" a "Mis entregas"', (tester) async {
      await openHome(tester);
      await state.session.login('repartidor@quillaexpress.test', 'repartidor123');
      await state.partners.approve('r2');
      await tester.pump();

      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mis entregas'));
      await tester.pumpAndSettle();
      expect(find.byType(CourierPanelScreen), findsOneWidget);
    });
  });

  testWidgets('desde el panel se ven los datos de la solicitud, sin otro botón al panel', (tester) async {
    await openHome(tester);
    await state.session.login('fogon@quillaexpress.test', 'demo123');
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(MaterialPageRoute(builder: (_) => const BusinessPanelScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Datos de mi solicitud'));
    await tester.pumpAndSettle();
    expect(find.text('Datos de tu solicitud'), findsOneWidget);
    expect(find.text('RUC'), findsOneWidget);
    expect(find.text('Abrir panel del negocio'), findsNothing);

    // "Atrás" vuelve al panel.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(BusinessPanelScreen), findsOneWidget);
  });
}
