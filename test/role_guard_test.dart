// test/role_guard_test.dart
//
// Protección por rol: solo el super admin abre el panel y el detalle de
// solicitudes; solo negocios y repartidores ven el estado de su solicitud.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/session.dart';
import 'package:app_delivey/screens/admin_panel_screen.dart';
import 'package:app_delivey/screens/application_detail_screen.dart';
import 'package:app_delivey/screens/partner_status_screen.dart';
import 'package:app_delivey/widgets/session_scope.dart';

import 'helpers/test_database.dart';

void main() {
  // Cuentas de ejemplo de mock_data.dart (null = sin sesión).
  const accounts = <String, String?>{
    'invitado': null,
    'cliente': 'demo@quillaexpress.test',
    'negocio': 'negocio@quillaexpress.test',
    'repartidor': 'repartidor@quillaexpress.test',
    'superadmin': 'admin@quillaexpress.test',
  };
  const passwords = {
    'demo@quillaexpress.test': 'demo123',
    'negocio@quillaexpress.test': 'negocio123',
    'repartidor@quillaexpress.test': 'repartidor123',
    'admin@quillaexpress.test': 'admin123',
  };

  /// Abre la app con la cuenta indicada y empuja [screen].
  Future<Session> openAs(WidgetTester tester, String? email, Widget screen) async {
    await tester.pumpWidget(QuillaExpressApp(state: await openTestAppState()));
    final context = tester.element(find.byType(Scaffold));
    final session = SessionScope.read(context);
    if (email != null) await session.login(email, passwords[email]!);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    await tester.pumpAndSettle();
    return session;
  }

  group('panel de administración', () {
    for (final entry in accounts.entries) {
      final allowed = entry.key == 'superadmin';
      testWidgets('${entry.key}: ${allowed ? 'puede' : 'no puede'} abrirlo', (tester) async {
        await openAs(tester, entry.value, const AdminPanelScreen());
        expect(find.text('Acceso restringido'), allowed ? findsNothing : findsWidgets);
        expect(find.text('Panel de administración'), allowed ? findsOneWidget : findsNothing);
      });
    }
  });

  group('detalle de una solicitud', () {
    for (final entry in accounts.entries) {
      final allowed = entry.key == 'superadmin';
      testWidgets('${entry.key}: ${allowed ? 'puede' : 'no puede'} abrirlo', (tester) async {
        await openAs(tester, entry.value, const ApplicationDetailScreen(applicationId: 'b5'));
        expect(find.text('Acceso restringido'), allowed ? findsNothing : findsWidgets);
        expect(find.text('Aprobar'), allowed ? findsOneWidget : findsNothing);
      });
    }
  });

  group('estado de la solicitud', () {
    for (final entry in accounts.entries) {
      final allowed = entry.key == 'negocio' || entry.key == 'repartidor';
      testWidgets('${entry.key}: ${allowed ? 'puede' : 'no puede'} abrirlo', (tester) async {
        await openAs(tester, entry.value, const PartnerStatusScreen());
        expect(find.text('Acceso restringido'), allowed ? findsNothing : findsWidgets);
        expect(find.text('Solicitud en revisión'), allowed ? findsOneWidget : findsNothing);
      });
    }
  });

  testWidgets('si el admin cierra sesión dentro del panel, se bloquea', (tester) async {
    final session = await openAs(tester, 'admin@quillaexpress.test', const AdminPanelScreen());
    expect(find.text('Panel de administración'), findsOneWidget);

    session.logout();
    await tester.pumpAndSettle();
    expect(find.text('Acceso restringido'), findsWidgets);
    expect(find.text('Panel de administración'), findsNothing);
  });
}
