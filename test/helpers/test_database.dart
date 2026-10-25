// test/helpers/test_database.dart
//
// Base de datos en memoria para las pruebas, con los datos de ejemplo.
// Usa SQLite sin isolate y un hash con 1 iteración para que las pruebas sean
// rápidas (la app real usa PasswordHasher.defaultIterations en otro isolate).

import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:app_delivey/core/utils/password_hasher.dart';
import 'package:app_delivey/data/app_database.dart';

const PasswordHasher testHasher = PasswordHasher(iterations: 1, useIsolate: false);

final String _schemaSql = File('assets/db/schema.sql').readAsStringSync();

/// Por defecto en memoria; [path] permite probar con un archivo temporal.
Future<AppDatabase> openTestDatabase({String path = inMemoryDatabasePath}) {
  sqfliteFfiInit();
  return AppDatabase.open(
    path: path,
    factory: databaseFactoryFfiNoIsolate,
    schemaSql: _schemaSql,
    hasher: testHasher,
  );
}
