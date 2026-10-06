// test/widget_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';

void main() {
  testWidgets('HomeScreen muestra el título QuillaExpress', (WidgetTester tester) async {
    await tester.pumpWidget(const QuillaExpressApp());

    expect(find.text('QuillaExpress'), findsOneWidget);
    expect(find.text('Iniciar Sesión'), findsOneWidget);
    expect(find.text('Registrarse'), findsOneWidget);
  });
}
