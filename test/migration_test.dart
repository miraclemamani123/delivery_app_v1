// test/migration_test.dart
//
// Migración del esquema 1 → 2 (estado "listo" e historial de estados): una
// base creada con la versión 1 se abre con la app actual y conserva todo.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:app_delivey/data/app_database.dart';

import 'helpers/test_database.dart';

void main() {
  late String path;

  /// Crea en un archivo una base versión 1 con un pedido en camino, uno
  /// entregado y su detalle y pago, como la tendría alguien que ya usaba la app.
  Future<void> createVersion1Database() async {
    sqfliteFfiInit();
    path = '${Directory.systemTemp.createTempSync('qx_v1').path}/v1.db';
    final schema = File('test/fixtures/schema_v1.sql').readAsStringSync();
    final hash = 'a' * 64, salt = 'b' * 32;

    final db = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          for (final statement in AppDatabase.splitStatements(schema)) {
            await db.execute(statement);
          }
        },
      ),
    );
    Future<void> sql(String statement) => db.execute(statement);
    await sql("INSERT INTO users (id, name, email, phone, role, password_hash, password_salt, password_iterations) VALUES "
        "(1, 'Cliente', 'cliente@quillaexpress.test', '900000001', 'cliente', '$hash', '$salt', 1), "
        "(2, 'Dueño', 'dueno@quillaexpress.test', '900000002', 'negocio', '$hash', '$salt', 1), "
        "(3, 'Repartidor', 'rep@quillaexpress.test', '900000003', 'repartidor', '$hash', '$salt', 1)");
    await sql("INSERT INTO categories (id, name) VALUES (1, 'Restaurante')");
    await sql('INSERT INTO businesses (id, owner_user_id, category_id, name, description, address, phone, '
        'delivery_min_minutes, delivery_max_minutes, delivery_fee_cents) VALUES '
        "(1, 2, 1, 'Fogón de Prueba', 'Comida de prueba del valle', 'Jr. Prueba 1', '900000002', 20, 30, 300)");
    await sql("UPDATE businesses SET status = 'aprobado' WHERE id = 1");
    await sql("INSERT INTO products (id, business_id, name, description, price_cents, max_per_order) VALUES "
        "(1, 1, 'Juane', 'Juane de gallina', 1500, 3)");
    await sql("INSERT INTO couriers (id, user_id, vehicle) VALUES (1, 3, 'bicicleta')");
    await sql("UPDATE couriers SET status = 'aprobado' WHERE id = 1");
    for (final id in [1050, 1051]) {
      await sql('INSERT INTO orders (id, customer_user_id, business_id, business_name, delivery_address, '
          'delivery_reference, subtotal_cents, delivery_fee_cents, total_cents, estimated_min_minutes, '
          'estimated_max_minutes, created_at) VALUES '
          "($id, 1, 1, 'Fogón de Prueba', 'Av. 1', 'Ref', 3000, 300, 3300, 20, 30, '2026-10-0${id - 1049} 10:00:00')");
      await sql("INSERT INTO order_items (order_id, product_id, product_name, unit_price_cents, quantity) "
          "VALUES ($id, 1, 'Juane', 1500, 2)");
      await sql("INSERT INTO payments (order_id, method, amount_cents) VALUES ($id, 'yape_plin', 3300)");
      await sql("UPDATE orders SET status = 'en_camino', courier_id = 1 WHERE id = $id");
    }
    await sql("UPDATE orders SET status = 'entregado' WHERE id = 1050");
    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 1);
    await db.close();
  }

  setUp(createVersion1Database);

  test('migra a la versión 2 sin perder ningún dato', () async {
    final database = await openTestDatabase(path: path);
    final db = database.db;
    Future<int> count(String table) async =>
        (await db.rawQuery('SELECT COUNT(*) AS n FROM $table')).first['n'] as int;

    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 2);
    expect(await count('users'), 3, reason: 'no se cargaron datos de ejemplo encima');
    expect(await count('orders'), 2);
    expect(await count('order_items'), 2, reason: 'el detalle no se borró en cascada');
    expect(await count('payments'), 2);

    final orders = await db.query('orders', columns: ['id', 'status', 'courier_id'], orderBy: 'id');
    expect(orders, [
      {'id': 1050, 'status': 'entregado', 'courier_id': 1},
      {'id': 1051, 'status': 'en_camino', 'courier_id': 1},
    ]);
    expect((await db.rawQuery('PRAGMA foreign_keys')).first.values.first, 1);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect((await db.rawQuery('PRAGMA integrity_check')).first.values.first, 'ok');
    await database.close();
  });

  test('los pedidos que existían empiezan su historial con su estado actual', () async {
    final database = await openTestDatabase(path: path);
    final history = await database.db.query('order_status_history', orderBy: 'order_id');
    expect(history.map((row) => (row['order_id'], row['status'], row['changed_at'])), [
      (1050, 'entregado', '2026-10-01 10:00:00'),
      (1051, 'en_camino', '2026-10-02 10:00:00'),
    ]);
    await database.close();
  });

  test('después de migrar valen las reglas nuevas', () async {
    final database = await openTestDatabase(path: path);
    final db = database.db;

    // Un pedido en camino ya no se puede cancelar (regla de la versión 2).
    await expectLater(db.update('orders', {'status': 'cancelado'}, where: 'id = 1051'), throwsA(isA<DatabaseException>()));
    // Sí se puede entregar, y queda en el historial.
    await db.update('orders', {'status': 'entregado'}, where: 'id = 1051');
    final last = await db.query('order_status_history', where: 'order_id = 1051', orderBy: 'id DESC', limit: 1);
    expect(last.single['status'], 'entregado');

    // El correlativo sigue después del último pedido, y existe el estado "listo".
    final id = await db.insert('orders', {
      'customer_user_id': 1, 'business_id': 1, 'business_name': 'Fogón de Prueba',
      'delivery_address': 'Av. 1', 'delivery_reference': 'Ref', 'subtotal_cents': 1500,
      'delivery_fee_cents': 300, 'total_cents': 1800, 'estimated_min_minutes': 20, 'estimated_max_minutes': 30,
    });
    expect(id, 1052);
    await db.update('orders', {'status': 'listo', 'courier_id': 1}, where: 'id = ?', whereArgs: [id]);
    await database.close();
  });

  test('borrar un pedido migrado sigue borrando su detalle (la cascada apunta a la tabla nueva)', () async {
    final database = await openTestDatabase(path: path);
    await database.db.delete('orders', where: 'id = 1050');
    expect(await database.db.query('order_items', where: 'order_id = 1050'), isEmpty);
    expect(await database.db.query('order_status_history', where: 'order_id = 1050'), isEmpty);
    await database.close();
  });

  test('una base nueva se crea directo en la versión 2', () async {
    final database = await openTestDatabase();
    expect((await database.db.rawQuery('PRAGMA user_version')).first.values.first, 2);
    await database.close();
  });
}
