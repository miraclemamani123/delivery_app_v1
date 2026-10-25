// test/app_map_test.dart
//
// Mapa de la app: marcadores, recorrido, elegir un punto tocando y aviso
// cuando no hay calles (sin internet; las pruebas nunca descargan nada).

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/core/theme/app_theme.dart';
import 'package:app_delivey/models/geo_point.dart';
import 'package:app_delivey/widgets/app_map.dart';

void main() {
  setUp(() => AppMap.useOnlineTiles = false);

  const negocio = (latitude: -12.8629, longitude: -72.6919);
  const casa = (latitude: -12.8641, longitude: -72.6908);

  Future<void> show(WidgetTester tester, AppMap map) => tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: Center(child: SizedBox(width: 340, child: map))),
      ));

  testWidgets('muestra los marcadores, el recorrido y el aviso sin calles', (tester) async {
    await show(tester, AppMap(
      markers: [MapMarkers.business(negocio, 'El Fogón'), MapMarkers.customer(casa)],
      route: const [negocio, casa],
    ));
    await tester.pumpAndSettle();

    expect(find.byTooltip('El Fogón'), findsOneWidget);
    expect(find.byTooltip('Punto de entrega'), findsOneWidget);
    expect(find.byType(PolylineLayer), findsOneWidget);
    expect(find.text('Sin conexión: el mapa se muestra sin calles.'), findsOneWidget);
    expect(find.byType(TileLayer), findsNothing);
  });

  testWidgets('tocar el mapa elige un punto cerca de lo que se ve', (tester) async {
    GeoPoint? chosen;
    await show(tester, AppMap(
      markers: [MapMarkers.business(negocio, 'El Fogón'), MapMarkers.customer(casa)],
      onTap: (point) => chosen = point,
    ));
    await tester.pumpAndSettle();

    await tester.tapAt(tester.getTopLeft(find.byType(FlutterMap)) + const Offset(30, 200));
    // El mapa espera a ver si es un doble toque antes de confirmar el toque.
    await tester.pump(const Duration(milliseconds: 500));

    expect(chosen, isNotNull);
    // El mapa está encuadrado en el centro de Quillabamba: el punto queda a
    // menos de 1 km del negocio.
    expect(GeoPoints.distanceMeters(chosen!, negocio), lessThan(1000));
  });

  test('distancia y punto intermedio', () {
    final meters = GeoPoints.distanceMeters(negocio, casa);
    expect(meters, inInclusiveRange(150, 200)); // ~ 175 m
    final middle = GeoPoints.lerp(negocio, casa, 0.5);
    expect(middle.latitude, closeTo(-12.8635, 0.00001));
    expect(GeoPoints.lerp(negocio, casa, 2), casa, reason: 'no se pasa del destino');
  });
}
