// test/battery_service_test.dart
//
// Batería del repartidor por el MethodChannel "quillaexpress/bateria".
// Las pruebas no tienen Android: se simula la respuesta del canal.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/courier_panel_screen.dart';
import 'package:app_delivey/services/battery_service.dart';

import 'helpers/test_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// El canal responde lo que devuelva [answer] (o nadie responde si es null).
  void mockChannel(Object? Function(MethodCall call)? answer) {
    messenger.setMockMethodCallHandler(
      BatteryService.channel,
      answer == null ? null : (call) async => answer(call),
    );
  }

  tearDown(() => mockChannel(null));

  group('BatteryService', () {
    test('sin el canal (escritorio, pruebas) devuelve null, sin error', () async {
      expect(await BatteryService.batteryLevel(), isNull);
    });

    test('devuelve el porcentaje que informa Android', () async {
      mockChannel((call) {
        expect(call.method, 'getBatteryLevel');
        return 54;
      });
      expect(await BatteryService.batteryLevel(), 54);
    });

    test('si Android responde error (no hay dato) devuelve null', () async {
      mockChannel((_) => throw PlatformException(code: 'UNAVAILABLE'));
      expect(await BatteryService.batteryLevel(), isNull);
    });

    test('un valor fuera de 0-100 se descarta', () async {
      mockChannel((_) => 140);
      expect(await BatteryService.batteryLevel(), isNull);
    });
  });

  group('panel del repartidor', () {
    late AppState state;

    setUp(() async => state = await openTestAppState());
    tearDown(() => state.database.close());

    Future<void> openPanel(WidgetTester tester) async {
      tester.view.physicalSize = const Size(500, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await state.session.login('carlos@quillaexpress.test', 'demo123');
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => const CourierPanelScreen()));
      await tester.pumpAndSettle();
    }

    testWidgets('sin soporte no muestra la batería', (tester) async {
      await openPanel(tester);
      expect(find.textContaining('Batería'), findsNothing);
      expect(find.text('Disponible'), findsOneWidget);
    });

    testWidgets('muestra el porcentaje de batería', (tester) async {
      mockChannel((_) => 76);
      await openPanel(tester);
      expect(find.text('Batería: 76 %'), findsOneWidget);
    });

    testWidgets('con poca batería avisa al ponerse disponible, sin bloquear', (tester) async {
      mockChannel((_) => 15);
      await openPanel(tester);
      expect(find.text('Batería: 15 % · baja, carga tu celular'), findsOneWidget);

      await tester.tap(find.byType(Switch)); // queda "No disponible"
      await tester.pumpAndSettle();
      expect(find.textContaining('tu batería está en'), findsNothing);

      await tester.tap(find.byType(Switch)); // vuelve a "Disponible"
      await tester.pumpAndSettle();
      expect(find.text('Disponible'), findsOneWidget, reason: 'igual se puso disponible');
      expect(find.textContaining('tu batería está en 15 %'), findsOneWidget);
    });
  });
}
