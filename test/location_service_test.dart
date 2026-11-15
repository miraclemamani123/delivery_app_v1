// test/location_service_test.dart
//
// Flujo del permiso de ubicación (Fase 6, Etapa 2) con un GPS falso:
// GPS apagado, permiso negado, bloqueado, aproximado, sin soporte y plugin
// que falla. La app nunca se cierra y explica cada caso.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/courier_panel_screen.dart';
import 'package:app_delivey/services/location_service.dart';

import 'helpers/fake_location_backend.dart';
import 'helpers/test_database.dart';

void main() {
  late FakeLocationBackend gps;

  setUp(() => LocationService.backend = gps = FakeLocationBackend());
  tearDown(() => LocationService.backend = const GeolocatorBackend());

  /// Pantalla con un botón que corre el flujo y guarda el resultado.
  Future<LocationAccess?> Function() startFlow(WidgetTester tester) {
    LocationAccess? result;
    var done = false;
    return () async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await LocationService.ensurePermission(context, purpose: 'probar');
              done = true;
            },
            child: const Text('Pedir'),
          ),
        ),
      ));
      await tester.tap(find.text('Pedir'));
      await tester.pumpAndSettle();
      return done ? result : null;
    };
  }

  /// Termina el flujo tocando [button] en el diálogo abierto.
  Future<void> answer(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  testWidgets('con permiso y precisión, no pregunta nada', (tester) async {
    expect(await startFlow(tester)(), LocationAccess.granted);
    expect(find.byType(AlertDialog), findsNothing);
    expect(gps.requestCount, 0);
  });

  testWidgets('en escritorio no pregunta y sigue como antes', (tester) async {
    gps.isSupportedPlatform = false;
    expect(await startFlow(tester)(), LocationAccess.unsupported);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('si el plugin falla, responde "sin soporte" sin cerrar la app', (tester) async {
    gps.throwError = MissingPluginException();
    expect(await startFlow(tester)(), LocationAccess.unsupported);
    gps.throwError = PlatformException(code: 'ERROR');
    expect(await startFlow(tester)(), LocationAccess.unsupported);
  });

  testWidgets('GPS apagado: ofrece abrir los ajustes de ubicación', (tester) async {
    gps.serviceEnabled = false;
    await startFlow(tester)();
    expect(find.text('Activa la ubicación'), findsOneWidget);
    await answer(tester, 'Abrir ajustes');
    expect(gps.openLocationSettingsCount, 1);
  });

  testWidgets('permiso no dado: primero explica y luego pide el del sistema', (tester) async {
    gps.permission = LocationPermission.denied;
    await startFlow(tester)();
    expect(find.text('Permiso de ubicación'), findsOneWidget);
    expect(gps.requestCount, 0, reason: 'el diálogo propio va antes que el del sistema');
    await answer(tester, 'Continuar');
    expect(gps.requestCount, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('si en el diálogo propio dice "Ahora no", no se pide el permiso', (tester) async {
    gps.permission = LocationPermission.denied;
    await startFlow(tester)();
    await answer(tester, 'Ahora no');
    expect(gps.requestCount, 0);
  });

  testWidgets('"No volver a preguntar": ofrece abrir los ajustes de la app', (tester) async {
    gps.permission = LocationPermission.deniedForever;
    await startFlow(tester)();
    expect(find.text('Permiso de ubicación bloqueado'), findsOneWidget);
    await answer(tester, 'Abrir ajustes');
    expect(gps.openAppSettingsCount, 1);
  });

  testWidgets('ubicación aproximada: avisa que se necesita la precisa', (tester) async {
    gps.accuracyStatus = LocationAccuracyStatus.reduced;
    await startFlow(tester)();
    expect(find.text('Se necesita la ubicación precisa'), findsOneWidget);
    await answer(tester, 'Ahora no');
    expect(gps.openAppSettingsCount, 0);
  });

  test('hasPermission no pregunta y es false sin soporte', () async {
    expect(await LocationService.hasPermission(), isTrue);
    gps.accuracyStatus = LocationAccuracyStatus.reduced;
    expect(await LocationService.hasPermission(), isFalse);
    gps.isSupportedPlatform = false;
    expect(await LocationService.hasPermission(), isFalse);
  });

  group('botón "Disponible" del repartidor', () {
    late AppState state;

    setUp(() async {
      state = await openTestAppState();
      LocationService.backend = gps; // openTestAppState lo deja sin GPS
    });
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
      // Carlos empieza disponible: se apaga para poder volver a prenderlo.
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
    }

    testWidgets('pide el permiso al ponerse disponible, no al abrir el panel', (tester) async {
      gps.permission = LocationPermission.denied;
      await openPanel(tester);
      expect(find.text('Permiso de ubicación'), findsNothing);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Permiso de ubicación'), findsOneWidget);
      await answer(tester, 'Continuar');
      expect(gps.requestCount, 1);
      expect(find.text('Disponible'), findsOneWidget);
    });

    testWidgets('sin permiso igual queda disponible y avisa que será estimada', (tester) async {
      gps.permission = LocationPermission.denied;
      gps.permissionAfterRequest = LocationPermission.denied;
      await openPanel(tester);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await answer(tester, 'Continuar');
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.textContaining('El cliente verá una posición estimada'), findsOneWidget);
    });
  });
}
