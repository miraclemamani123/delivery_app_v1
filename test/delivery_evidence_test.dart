// test/delivery_evidence_test.dart
//
// Foto de evidencia de entrega (Fase 6, Etapa 5): con cámara, sin cámara
// (Windows/Linux: archivo o sin foto), si cancela no se entrega, y el
// cliente ve la foto, la hora y la ubicación. Cámara y GPS son falsos.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:app_delivey/data/app_database.dart';
import 'package:app_delivey/data/orders_dao.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business_panel.dart';
import 'package:app_delivey/models/courier_panel.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/screens/courier_panel_screen.dart';
import 'package:app_delivey/screens/orders_screen.dart';
import 'package:app_delivey/services/delivery_photo_service.dart';
import 'package:app_delivey/services/location_service.dart';

import 'helpers/fake_location_backend.dart';
import 'helpers/fake_photo_backend.dart';
import 'helpers/test_database.dart';

void main() {
  late AppState state;
  late FakePhotoBackend camera;
  late String sourcePhoto;

  setUp(() async {
    state = await openTestAppState();
    DeliveryPhotoService.backend = camera = FakePhotoBackend();
    // Una "foto" de origen, como la que deja image_picker en una carpeta temporal.
    final temp = Directory.systemTemp.createTempSync('qx_photo');
    sourcePhoto = p.join(temp.path, 'image_picker_123.jpg');
    File(sourcePhoto).writeAsBytesSync(List.filled(64, 7));
  });
  tearDown(() async {
    final evidence = Directory(p.join(state.database.filesDirectory, AppDatabase.evidenceFolder));
    if (evidence.existsSync()) evidence.deleteSync(recursive: true);
    await state.database.close();
  });

  /// Pedido del Usuario Demo al Fogón, recogido por Carlos (en camino).
  Future<String> orderOnTheWay() async {
    await state.session.login('demo@quillaexpress.test', 'demo123');
    final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
    state.cart.add(business.products.first, business);
    final placed = await state.session.placeOrder(
      cart: state.cart,
      address: 'Av. Ejemplo 100',
      reference: 'Casa azul',
      method: PaymentMethod.yapePlin,
      deliveryLocation: (latitude: -12.8660, longitude: -72.6930),
    );
    state.cart.clear();
    state.session.logout();
    final id = placed.order!.id;
    final fogon = BusinessPanel(state.database, state.partners, ownerEmail: 'fogon@quillaexpress.test');
    await fogon.loadOrders();
    await fogon.changeOrderStatus(fogon.orders.firstWhere((o) => o.id == id), OrderStatus.listo);
    final carlos = CourierPanel(state.database, state.partners, courierEmail: 'carlos@quillaexpress.test');
    await carlos.loadOrders();
    await carlos.markPickedUp(carlos.toPickUp.firstWhere((o) => o.id == id));
    carlos.dispose();
    return id;
  }

  Future<List<Map<String, Object?>>> evidenceRows() => state.database.db.query('delivery_evidence');

  group('servicio y base', () {
    test('saveCopy guarda la foto en la carpeta de la app y devuelve la ruta relativa', () async {
      final relative = await DeliveryPhotoService.saveCopy(state.database, sourcePhoto, 'QX-1050');
      expect(relative, startsWith('evidencias/QX-1050-'));
      expect(relative, endsWith('.jpg'));
      final copy = File(p.join(state.database.filesDirectory, relative));
      expect(copy.existsSync(), isTrue);
      expect(copy.readAsBytesSync(), File(sourcePhoto).readAsBytesSync());

      await DeliveryPhotoService.deleteCopy(state.database, relative);
      expect(copy.existsSync(), isFalse);
    });

    test('entregar con foto y ubicación guarda la evidencia en la misma transacción', () async {
      final id = await orderOnTheWay();
      final relative = await DeliveryPhotoService.saveCopy(state.database, sourcePhoto, id);
      final dao = OrdersDao(state.database);
      expect(
        await dao.markDelivered('carlos@quillaexpress.test', id,
            photoPath: relative, location: (latitude: -12.8661, longitude: -72.6931)),
        isNull,
      );

      final order = (await dao.ordersOf('demo@quillaexpress.test')).firstWhere((o) => o.id == id);
      expect(order.status, OrderStatus.entregado);
      final evidence = order.deliveryEvidence!;
      expect(evidence.photoPath, p.join(state.database.filesDirectory, relative), reason: 'ruta completa');
      expect(File(evidence.photoPath!).existsSync(), isTrue);
      expect(evidence.location, (latitude: -12.8661, longitude: -72.6931));
      expect(DateTime.now().difference(evidence.takenAt).inMinutes, lessThan(2));
    });

    test('si no se pudo entregar, no queda evidencia', () async {
      final id = await orderOnTheWay();
      final dao = OrdersDao(state.database);
      expect(await dao.markDelivered('fogon@quillaexpress.test', id, photoPath: 'evidencias/x.jpg'), isNotNull);
      expect(await evidenceRows(), isEmpty);
    });

    test('sin foto ni ubicación se entrega sin evidencia', () async {
      final id = await orderOnTheWay();
      expect(await OrdersDao(state.database).markDelivered('carlos@quillaexpress.test', id), isNull);
      expect(await evidenceRows(), isEmpty);
    });

    test('restablecer los datos de ejemplo borra las fotos de evidencia', () async {
      final relative = await DeliveryPhotoService.saveCopy(state.database, sourcePhoto, 'QX-1050');
      await state.database.resetToSampleData();
      expect(File(p.join(state.database.filesDirectory, relative)).existsSync(), isFalse);
    });

    test('si la cámara falla responde "failed", sin cerrar la app', () async {
      camera
        ..supportsCamera = true
        ..cameraError = PlatformException(code: 'no_available_camera');
      expect((await DeliveryPhotoService.takePhoto()).status, PhotoStatus.failed);
      camera.cameraError = MissingPluginException();
      expect((await DeliveryPhotoService.takePhoto()).status, PhotoStatus.failed);
    });
  });

  group('pantalla del repartidor', () {
    Future<void> openPanelOnTheWay(WidgetTester tester) async {
      tester.view.physicalSize = const Size(500, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await state.session.login('carlos@quillaexpress.test', 'demo123');
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => const CourierPanelScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('En camino'));
      await tester.pumpAndSettle();
      // Confirma "Marcar entregado" del pedido más reciente.
      await tester.tap(find.text('Marcar entregado').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, entregado'));
    }

    /// Deja correr la copia del archivo (tiempo real) y lo que sigue después
    /// de cada paso (reloj de la prueba), varias veces, y redibuja.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<OrderStatus> statusOf(String id) async {
      final orders = await OrdersDao(state.database).ordersOf('demo@quillaexpress.test');
      return orders.firstWhere((o) => o.id == id).status;
    }

    testWidgets('con cámara: toma la foto, guarda la ubicación y entrega', (tester) async {
      final id = (await tester.runAsync(orderOnTheWay))!;
      camera
        ..supportsCamera = true
        ..cameraResult = sourcePhoto;
      LocationService.backend = FakeLocationBackend(position: (latitude: -12.8662, longitude: -72.6932));

      await openPanelOnTheWay(tester);
      await settle(tester);

      expect(camera.cameraCount, 1);
      expect(find.text('Pedido $id entregado con foto de evidencia y ubicación. ¡Buen trabajo!'), findsOneWidget);
      final rows = (await tester.runAsync(evidenceRows))!;
      expect(rows.single['photo_path'], startsWith('evidencias/$id-'));
      expect(rows.single['latitude'], -12.8662);
      expect((await tester.runAsync(() => statusOf(id)))!, OrderStatus.entregado);
    });

    testWidgets('si cierra la cámara sin foto, NO se marca entregado y se avisa', (tester) async {
      final id = (await tester.runAsync(orderOnTheWay))!;
      camera
        ..supportsCamera = true
        ..cameraResult = null; // canceló
      await openPanelOnTheWay(tester);
      await settle(tester);

      expect(find.textContaining('No se marcó como entregado: falta la foto de evidencia'), findsOneWidget);
      expect((await tester.runAsync(() => statusOf(id)))!, OrderStatus.enCamino);
      expect((await tester.runAsync(evidenceRows))!, isEmpty);
    });

    testWidgets('sin cámara (Windows/Linux): elige una imagen desde un archivo', (tester) async {
      final id = (await tester.runAsync(orderOnTheWay))!;
      camera.fileResult = sourcePhoto;
      await openPanelOnTheWay(tester);
      await tester.pumpAndSettle();

      expect(find.text('Este equipo no tiene cámara'), findsOneWidget);
      expect(camera.cameraCount, 0);
      await tester.tap(find.text('Elegir imagen'));
      await settle(tester);

      expect(find.text('Pedido $id entregado con foto de evidencia. ¡Buen trabajo!'), findsOneWidget);
      final rows = (await tester.runAsync(evidenceRows))!;
      expect(rows.single['photo_path'], startsWith('evidencias/'));
      expect(rows.single['latitude'], isNull, reason: 'sin GPS no hay ubicación');
    });

    testWidgets('sin cámara: si no elige imagen, no se entrega', (tester) async {
      final id = (await tester.runAsync(orderOnTheWay))!;
      camera.fileResult = null;
      await openPanelOnTheWay(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elegir imagen'));
      await settle(tester);

      expect(find.text('No se marcó como entregado: no elegiste una imagen.'), findsOneWidget);
      expect((await tester.runAsync(() => statusOf(id)))!, OrderStatus.enCamino);
    });

    testWidgets('si la cámara falla, ofrece archivo o entregar sin foto', (tester) async {
      final id = (await tester.runAsync(orderOnTheWay))!;
      camera
        ..supportsCamera = true
        ..cameraError = PlatformException(code: 'camera_access_denied');
      await openPanelOnTheWay(tester);
      await tester.pumpAndSettle();

      expect(find.text('No se pudo abrir la cámara'), findsOneWidget);
      await tester.tap(find.text('Entregar sin foto'));
      await settle(tester);
      expect(find.text('Pedido $id entregado sin foto. ¡Buen trabajo!'), findsOneWidget);
    });
  });

  testWidgets('el cliente ve la foto, la hora y la ubicación de su pedido entregado', (tester) async {
    final id = (await tester.runAsync(() async {
      final id = await orderOnTheWay();
      final relative = await DeliveryPhotoService.saveCopy(state.database, sourcePhoto, id);
      await OrdersDao(state.database).markDelivered('carlos@quillaexpress.test', id,
          photoPath: relative, location: (latitude: -12.8661, longitude: -72.6931));
      await state.session.login('demo@quillaexpress.test', 'demo123');
      return id;
    }))!;

    tester.view.physicalSize = const Size(500, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(QuillaExpressApp(state: state));
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(MaterialPageRoute(builder: (_) => const OrdersScreen()));
    await tester.pumpAndSettle();

    // Solo el pedido nuevo tiene evidencia (los de ejemplo se entregaron sin ella).
    expect(find.text('Ver evidencia de entrega'), findsOneWidget);
    await tester.tap(find.text('Ver evidencia de entrega'));
    await tester.pumpAndSettle();

    expect(find.text('Evidencia de entrega · $id'), findsOneWidget);
    expect(find.textContaining('Entregado el '), findsOneWidget);
    expect(find.text('Por Carlos Demo'), findsOneWidget);
    expect(find.bySemanticsLabel('Foto de la entrega del pedido $id'), findsOneWidget);
    expect(find.text('-12.86610, -72.69310'), findsOneWidget);
    expect(find.byTooltip('Lugar de la entrega'), findsOneWidget);
  });
}
