// test/helpers/test_database.dart
//
// Base de datos en memoria para las pruebas, con los datos de ejemplo.
// Usa SQLite sin isolate y un hash con 1 iteración para que las pruebas sean
// rápidas (la app real usa PasswordHasher.defaultIterations en otro isolate).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:app_delivey/core/utils/password_hasher.dart';
import 'package:app_delivey/data/app_database.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/services/battery_service.dart';
import 'package:app_delivey/services/biometric_service.dart';
import 'package:app_delivey/services/delivery_photo_service.dart';
import 'package:app_delivey/services/gemini_service.dart';
import 'package:app_delivey/services/location_service.dart';
import 'package:app_delivey/widgets/app_map.dart';

import 'fake_biometric_backend.dart';
import 'fake_location_backend.dart';
import 'fake_photo_backend.dart';

const PasswordHasher testHasher = PasswordHasher(iterations: 1, useIsolate: false);

final String _schemaSql = File('assets/db/schema.sql').readAsStringSync();

/// Por defecto en memoria; [path] permite probar con un archivo temporal.
Future<AppDatabase> openTestDatabase({String path = inMemoryDatabasePath}) {
  sqfliteFfiInit();
  // Las pruebas no usan internet: el mapa se dibuja sin calles.
  AppMap.useOnlineTiles = false;
  // Ni GPS: como en escritorio (el geolocator real nunca respondería aquí).
  // Las pruebas que lo necesitan ponen su FakeLocationBackend después.
  LocationService.backend = FakeLocationBackend(isSupportedPlatform: false);
  // Ni cámara: como en escritorio (sin foto que elegir).
  DeliveryPhotoService.backend = FakePhotoBackend();
  // Ni huella: el pago sigue el flujo de siempre.
  BiometricService.backend = FakeBiometricBackend(isSupportedPlatform: false);
  // Ni IA: sin clave (el asistente se oculta) y, si una prueba pone clave
  // sin su propio cliente falso, la "red" falla en vez de usar internet.
  GeminiService.apiKey = '';
  GeminiService.clientFactory = () => MockClient((_) async => throw http.ClientException('Sin red en pruebas'));
  // Ni batería: el canal responde "no implementado" (en las pruebas de
  // widgets, un canal sin respuesta simulada se quedaría esperando).
  TestWidgetsFlutterBinding.ensureInitialized()
      .defaultBinaryMessenger
      .setMockMethodCallHandler(BatteryService.channel, (_) async => null);
  return AppDatabase.open(
    path: path,
    factory: databaseFactoryFfiNoIsolate,
    schemaSql: _schemaSql,
    loadMigration: (version) async => File('assets/db/migrations/v$version.sql').readAsStringSync(),
    hasher: testHasher,
  );
}

/// Estado completo de la app (sesión, negocios y carrito) sobre una base nueva.
Future<AppState> openTestAppState() async => AppState.load(await openTestDatabase());
