// test/widget_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/about_screen.dart';

import 'helpers/test_database.dart';

void main() {
  testWidgets('HomeScreen muestra el título QuillaExpress', (WidgetTester tester) async {
    await tester.pumpWidget(QuillaExpressApp(state: await openTestAppState()));

    expect(find.text('QuillaExpress'), findsOneWidget);
    expect(find.text('Iniciar Sesión'), findsOneWidget);
    expect(find.text('Registrarse'), findsOneWidget);
  });

  testWidgets('Acerca de: pulsación larga en la versión restablece los datos', (tester) async {
    final database = await openTestDatabase();
    await database.db.delete('favorites');
    await tester.pumpWidget(QuillaExpressApp(state: await AppState.load(database)));
    final context = tester.element(find.byType(Scaffold).first);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutScreen()));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Versión 1.0.0'));
    await tester.pumpAndSettle();
    expect(find.text('Restablecer datos de ejemplo'), findsOneWidget);

    await tester.tap(find.text('Restablecer'));
    await tester.pumpAndSettle();
    expect(find.text('Datos de ejemplo restablecidos'), findsOneWidget);
    final favorites = await database.db.rawQuery('SELECT COUNT(*) AS n FROM favorites');
    expect(favorites.first['n'], 2);
  });
}
