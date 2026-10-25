// test/database_test.dart
//
// Servicio de base de datos: crea las tablas con las llaves foráneas activas,
// carga los datos de ejemplo solo si está vacía y se puede restablecer.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/data/app_database.dart';
import 'package:app_delivey/data/mock_data.dart';

import 'helpers/test_database.dart';

void main() {
  late AppDatabase database;

  setUp(() async => database = await openTestDatabase());
  tearDown(() => database.close());

  Future<int> count(String table) async =>
      (await database.db.rawQuery('SELECT COUNT(*) AS n FROM $table')).first['n'] as int;

  test('crea todas las tablas y activa las llaves foráneas', () async {
    final tables = await database.db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
    );
    expect(tables.map((row) => row['name']), [
      'businesses', 'categories', 'couriers', 'favorites', 'order_items',
      'order_status_history', 'orders', 'payments', 'products', 'users',
    ]);
    final foreignKeys = await database.db.rawQuery('PRAGMA foreign_keys');
    expect(foreignKeys.first.values.first, 1);
  });

  test('carga los datos de ejemplo de mock_data.dart', () async {
    expect(await count('users'), MockData.users.length + MockData.partnerUsers.length);
    expect(await count('businesses'), MockData.businessApplications.length);
    expect(await count('couriers'), MockData.courierApplications.length);
    expect(await count('orders'), MockData.orders.length);
    expect(await count('payments'), MockData.orders.length);
    expect(await count('favorites'), MockData.favoriteBusinessIds.length);

    final approved = await database.db.query('businesses', where: "status = 'aprobado'");
    expect(approved.length, 4);
    final pending = await database.db.query('businesses', columns: ['id'], where: "status = 'pendiente'");
    expect(pending.single['id'], 5);
  });

  test('las claves se guardan con hash y sal, nunca en texto plano', () async {
    final users = await database.db.query('users');
    for (final user in users) {
      expect((user['password_hash'] as String).length, 64);
      expect((user['password_salt'] as String).length, 32);
      expect(user.values, isNot(contains('demo123')));
    }
    final salts = users.map((user) => user['password_salt']).toSet();
    expect(salts.length, users.length, reason: 'cada usuario tiene su propia sal');
  });

  test('los pedidos de ejemplo cuadran y el siguiente número es el 1043', () async {
    final orders = await database.db.query('orders', orderBy: 'id DESC');
    expect(orders.map((order) => DbIds.order(order['id'] as int)), ['QX-1042', 'QX-1038', 'QX-1031']);
    expect(orders.map((order) => order['total_cents']), [4600, 2600, 1000]);
    final sequence = await database.db.rawQuery("SELECT seq FROM sqlite_sequence WHERE name = 'orders'");
    expect(sequence.single['seq'], 1042);
  });

  test('si la base ya tiene datos, no los vuelve a cargar', () async {
    // Se abre otra vez la misma base (un archivo temporal).
    final path = '${Directory.systemTemp.createTempSync('qx').path}/test.db';
    final first = await openTestDatabase(path: path);
    await first.db.delete('favorites');
    await first.close();

    final second = await openTestDatabase(path: path);
    expect((await second.db.rawQuery('SELECT COUNT(*) AS n FROM favorites')).first['n'], 0);
    expect((await second.db.rawQuery('SELECT COUNT(*) AS n FROM users')).first['n'], 9);
    await second.close();
  });

  test('restablecer borra lo creado y vuelve a los datos de ejemplo', () async {
    await database.db.delete('favorites');
    await database.db.update('businesses', {'status': 'aprobado'}, where: 'id = 5');

    await database.resetToSampleData();

    expect(await count('favorites'), MockData.favoriteBusinessIds.length);
    final juguera = await database.db.query('businesses', columns: ['status'], where: 'id = 5');
    expect(juguera.single['status'], 'pendiente');
    final foreignKeys = await database.db.rawQuery('PRAGMA foreign_keys');
    expect(foreignKeys.first.values.first, 1, reason: 'las llaves foráneas siguen activas');
  });

  group('mensajes de error', () {
    test('un trigger muestra su propio mensaje', () async {
      Object? error;
      try {
        await database.db.insert('order_items', {
          'order_id': 1042, 'product_id': 12, 'product_name': 'Cecina',
          'unit_price_cents': 2000, 'quantity': 1,
        });
      } catch (e) {
        error = e;
      }
      expect(DbErrors.message(error!), 'El pedido ya fue pagado y no se puede modificar');
    });

    test('un correo repetido tiene un mensaje claro', () async {
      Object? error;
      try {
        await database.db.rawInsert(
          'INSERT INTO users (name, email, phone, password_hash, password_salt, password_iterations) '
          'SELECT name, email, phone, password_hash, password_salt, 1 FROM users LIMIT 1',
        );
      } catch (e) {
        error = e;
      }
      expect(DbErrors.message(error!), 'Ya existe una cuenta con ese correo');
    });
  });

  test('separa el script respetando los triggers y sin los PRAGMA', () {
    final statements = AppDatabase.splitStatements('''
      PRAGMA foreign_keys = ON;
      CREATE TABLE a (id INTEGER); -- comentario
      CREATE TRIGGER t BEFORE INSERT ON a
      BEGIN
        SELECT 1;
        SELECT 2;
      END;
    ''');
    expect(statements.length, 2);
    expect(statements[1], contains('SELECT 2;'));
  });
}
