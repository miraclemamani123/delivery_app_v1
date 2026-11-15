// test/migration_test.dart
//
// Migraciones del esquema: una base creada con una versión anterior se abre
// con la app actual (versión 5) y conserva todo.
// - 1 → 2: estado "listo" e historial de estados.
// - 2 → 3: ubicaciones del mapa.
// - 3 → 4: cola de pedidos, botón "Disponible" y reembolsos.
// - 4 → 5: posición real del repartidor y evidencia de entrega (Fase 6).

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

  test('de la versión 1 migra hasta la actual sin perder ningún dato', () async {
    final database = await openTestDatabase(path: path);
    final db = database.db;
    Future<int> count(String table) async =>
        (await db.rawQuery('SELECT COUNT(*) AS n FROM $table')).first['n'] as int;

    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, AppDatabase.schemaVersion);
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

  test('una base nueva se crea directo en la versión actual', () async {
    final database = await openTestDatabase();
    expect((await database.db.rawQuery('PRAGMA user_version')).first.values.first, AppDatabase.schemaVersion);
    await database.close();
  });

  group('2 → 3: ubicaciones del mapa', () {
    late String v2Path;

    setUp(() async {
      v2Path = '${Directory.systemTemp.createTempSync('qx_v2').path}/v2.db';
      final schema = File('test/fixtures/schema_v2.sql').readAsStringSync();
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        v2Path,
        options: OpenDatabaseOptions(
          version: 2,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) async {
            for (final statement in AppDatabase.splitStatements(schema)) {
              await db.execute(statement);
            }
          },
        ),
      );
      final hash = 'a' * 64, salt = 'b' * 32;
      await db.execute("INSERT INTO users (id, name, email, phone, role, password_hash, password_salt, password_iterations) VALUES "
          "(1, 'Cliente', 'cliente@quillaexpress.test', '900000001', 'cliente', '$hash', '$salt', 1), "
          "(2, 'Jorge', 'fogon@quillaexpress.test', '900000101', 'negocio', '$hash', '$salt', 1), "
          "(3, 'Otro', 'otro@quillaexpress.test', '900000102', 'negocio', '$hash', '$salt', 1)");
      await db.execute("INSERT INTO categories (id, name) VALUES (1, 'Restaurante')");
      // Un negocio de ejemplo (por su nombre) y uno creado por un usuario.
      await db.execute('INSERT INTO businesses (id, owner_user_id, category_id, name, description, address, phone, '
          'delivery_min_minutes, delivery_max_minutes, delivery_fee_cents) VALUES '
          "(1, 2, 1, 'Restaurante El Fogón Quillabambino', 'Comida típica de la selva', 'Jr. Espinar 245', '900000101', 30, 40, 400), "
          "(2, 3, 1, 'Negocio Nuevo', 'Un negocio creado por un usuario', 'Jr. Otro 1', '900000102', 30, 40, 300)");
      await db.execute("UPDATE businesses SET status = 'aprobado'");
      await db.execute("INSERT INTO products (id, business_id, name, description, price_cents, max_per_order) VALUES "
          "(1, 1, 'Juane', 'Juane de gallina', 1500, 3)");
      await db.execute('INSERT INTO orders (id, customer_user_id, business_id, business_name, delivery_address, '
          'delivery_reference, subtotal_cents, delivery_fee_cents, total_cents, estimated_min_minutes, '
          'estimated_max_minutes) VALUES '
          "(1060, 1, 1, 'Restaurante El Fogón Quillabambino', 'Jr. Espinar 312, Quillabamba', 'Ref', 1500, 400, 1900, 30, 40), "
          "(1061, 1, 1, 'Restaurante El Fogón Quillabambino', 'Av. Otra 9', 'Ref', 1500, 400, 1900, 30, 40)");
      for (final id in [1060, 1061]) {
        await db.execute("INSERT INTO order_items (order_id, product_id, product_name, unit_price_cents, quantity) "
            "VALUES ($id, 1, 'Juane', 1500, 1)");
      }
      await db.close();
    });

    test('agrega las columnas y ubica los datos de ejemplo', () async {
      final database = await openTestDatabase(path: v2Path);
      final db = database.db;
      expect((await db.rawQuery('PRAGMA user_version')).first.values.first, AppDatabase.schemaVersion);

      final businesses = await db.query('businesses', columns: ['id', 'latitude', 'longitude'], orderBy: 'id');
      expect(businesses, [
        {'id': 1, 'latitude': -12.8629, 'longitude': -72.6919},
        {'id': 2, 'latitude': null, 'longitude': null}, // creado por un usuario: sin ubicación
      ]);
      final orders = await db.query('orders', columns: ['id', 'delivery_latitude'], orderBy: 'id');
      expect(orders, [
        {'id': 1060, 'delivery_latitude': -12.8641}, // dirección de ejemplo
        {'id': 1061, 'delivery_latitude': null},
      ]);
      expect(await db.query('order_items'), hasLength(2));
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await database.close();
    });

    test('las coordenadas van juntas y el punto de entrega no cambia', () async {
      final database = await openTestDatabase(path: v2Path);
      final db = database.db;
      await expectLater(db.update('businesses', {'latitude': -12.86}, where: 'id = 2'), throwsA(isA<DatabaseException>()));
      await expectLater(
          db.update('orders', {'delivery_latitude': -12.9}, where: 'id = 1060'), throwsA(isA<DatabaseException>()));
      await database.close();
    });
  });

  group('3 → 4: cola de pedidos, "Disponible" y reembolsos', () {
    late String v3Path;

    /// Base versión 3: un repartidor aprobado, un pedido en camino con él,
    /// uno cancelado pagado con Yape/Plin y otro cancelado en efectivo.
    setUp(() async {
      v3Path = '${Directory.systemTemp.createTempSync('qx_v3').path}/v3.db';
      final schema = File('test/fixtures/schema_v3.sql').readAsStringSync();
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        v3Path,
        options: OpenDatabaseOptions(
          version: 3,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) async {
            for (final statement in AppDatabase.splitStatements(schema)) {
              await db.execute(statement);
            }
          },
        ),
      );
      Future<void> sql(String statement) => db.execute(statement);
      final hash = 'a' * 64, salt = 'b' * 32;
      await sql("INSERT INTO users (id, name, email, phone, role, password_hash, password_salt, password_iterations) VALUES "
          "(1, 'Cliente', 'cliente@quillaexpress.test', '900000001', 'cliente', '$hash', '$salt', 1), "
          "(2, 'Dueño', 'dueno@quillaexpress.test', '900000002', 'negocio', '$hash', '$salt', 1), "
          "(3, 'Repartidor', 'rep@quillaexpress.test', '900000003', 'repartidor', '$hash', '$salt', 1)");
      await sql("INSERT INTO categories (id, name) VALUES (1, 'Restaurante')");
      await sql('INSERT INTO businesses (id, owner_user_id, category_id, name, description, address, phone, '
          'delivery_min_minutes, delivery_max_minutes, delivery_fee_cents, latitude, longitude) VALUES '
          "(1, 2, 1, 'Fogón de Prueba', 'Comida de prueba del valle', 'Jr. Prueba 1', '900000002', 20, 30, 300, -12.86, -72.69)");
      await sql("UPDATE businesses SET status = 'aprobado' WHERE id = 1");
      await sql("INSERT INTO products (id, business_id, name, description, price_cents, max_per_order) VALUES "
          "(1, 1, 'Juane', 'Juane de gallina', 1500, 3)");
      await sql("INSERT INTO couriers (id, user_id, vehicle) VALUES (1, 3, 'bicicleta')");
      await sql("UPDATE couriers SET status = 'aprobado' WHERE id = 1");
      const methods = {1070: 'yape_plin', 1071: 'yape_plin', 1072: 'efectivo', 1073: 'tarjeta'};
      for (final MapEntry(key: id, value: method) in methods.entries) {
        await sql('INSERT INTO orders (id, customer_user_id, business_id, business_name, delivery_address, '
            'delivery_reference, subtotal_cents, delivery_fee_cents, total_cents, estimated_min_minutes, '
            'estimated_max_minutes, created_at, delivery_latitude, delivery_longitude) VALUES '
            "($id, 1, 1, 'Fogón de Prueba', 'Av. 1', 'Ref', 1500, 300, 1800, 20, 30, '2026-10-20 10:00:00', -12.87, -72.70)");
        await sql("INSERT INTO order_items (order_id, product_id, product_name, unit_price_cents, quantity) "
            "VALUES ($id, 1, 'Juane', 1500, 1)");
        final cash = method == 'efectivo' ? ', 2000, 200' : ', NULL, NULL';
        await sql('INSERT INTO payments (order_id, method, amount_cents, cash_given_cents, change_cents) '
            "VALUES ($id, '$method', 1800$cash)");
      }
      await sql("UPDATE orders SET status = 'listo', courier_id = 1 WHERE id = 1070");
      await sql("UPDATE orders SET status = 'en_camino' WHERE id = 1070");
      await sql("UPDATE orders SET status = 'cancelado' WHERE id IN (1071, 1072)");
      await sql("UPDATE order_status_history SET changed_at = '2026-10-20 10:05:00' WHERE status = 'cancelado'");
      await db.close();
    });

    test('conserva los pedidos y los repartidores quedan disponibles', () async {
      final database = await openTestDatabase(path: v3Path);
      final db = database.db;
      expect((await db.rawQuery('PRAGMA user_version')).first.values.first, AppDatabase.schemaVersion);

      final orders = await db.query('orders',
          columns: ['id', 'status', 'courier_id', 'delivery_latitude'], orderBy: 'id');
      expect(orders, [
        {'id': 1070, 'status': 'en_camino', 'courier_id': 1, 'delivery_latitude': -12.87},
        {'id': 1071, 'status': 'cancelado', 'courier_id': null, 'delivery_latitude': -12.87},
        {'id': 1072, 'status': 'cancelado', 'courier_id': null, 'delivery_latitude': -12.87},
        {'id': 1073, 'status': 'en_preparacion', 'courier_id': null, 'delivery_latitude': -12.87},
      ]);
      expect(await db.query('order_items'), hasLength(4), reason: 'el detalle no se borró en cascada');
      expect(await db.query('payments'), hasLength(4));
      expect((await db.query('couriers', columns: ['available'])).single['available'], 1);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect((await db.rawQuery('PRAGMA integrity_check')).first.values.first, 'ok');
      await database.close();
    });

    test('los cancelados pagados con Yape/Plin o tarjeta reciben su reembolso', () async {
      final database = await openTestDatabase(path: v3Path);
      final refunds = await database.db.query('refunds', columns: ['order_id', 'amount_cents', 'refunded_at']);
      expect(refunds, [
        {'order_id': 1071, 'amount_cents': 1800, 'refunded_at': '2026-10-20 10:05:00'},
      ], reason: 'el cancelado en efectivo no se reembolsa');
      await database.close();
    });

    test('después de migrar valen la cola, el tope y los reembolsos', () async {
      final database = await openTestDatabase(path: v3Path);
      final db = database.db;

      // Un pedido listo ya puede esperar sin repartidor (cola)...
      await db.update('orders', {'status': 'listo'}, where: 'id = 1073');
      // ...pero no salir sin repartidor.
      await expectLater(db.update('orders', {'status': 'en_camino'}, where: 'id = 1073'),
          throwsA(isA<DatabaseException>()));
      // Un repartidor no disponible no recibe pedidos.
      await db.update('couriers', {'available': 0}, where: 'id = 1');
      await expectLater(db.update('orders', {'courier_id': 1}, where: 'id = 1073'), throwsA(isA<DatabaseException>()));
      await db.update('couriers', {'available': 1}, where: 'id = 1');
      await db.update('orders', {'courier_id': 1}, where: 'id = 1073');

      // Cancelar un pedido pagado con tarjeta crea su reembolso (trigger nuevo).
      final id = await db.insert('orders', {
        'customer_user_id': 1, 'business_id': 1, 'business_name': 'Fogón de Prueba',
        'delivery_address': 'Av. 1', 'delivery_reference': 'Ref', 'subtotal_cents': 1500,
        'delivery_fee_cents': 300, 'total_cents': 1800, 'estimated_min_minutes': 20, 'estimated_max_minutes': 30,
      });
      expect(id, 1074, reason: 'el correlativo sigue después del último pedido');
      await db.insert('order_items',
          {'order_id': id, 'product_id': 1, 'product_name': 'Juane', 'unit_price_cents': 1500, 'quantity': 1});
      await db.insert('payments', {'order_id': id, 'method': 'tarjeta', 'amount_cents': 1800});
      await db.update('orders', {'status': 'cancelado'}, where: 'id = ?', whereArgs: [id]);
      expect(await db.query('refunds', where: 'order_id = ?', whereArgs: [id]), hasLength(1));

      // La cascada apunta a la tabla nueva.
      await db.delete('orders', where: 'id = ?', whereArgs: [id]);
      expect(await db.query('refunds', where: 'order_id = ?', whereArgs: [id]), isEmpty);
      await database.close();
    });
  });

  group('4 → 5: posición real del repartidor y evidencia de entrega', () {
    late String v4Path;

    /// Base versión 4: un pedido en camino y otro entregado, con su pago.
    setUp(() async {
      v4Path = '${Directory.systemTemp.createTempSync('qx_v4').path}/v4.db';
      final schema = File('test/fixtures/schema_v4.sql').readAsStringSync();
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        v4Path,
        options: OpenDatabaseOptions(
          version: 4,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) async {
            for (final statement in AppDatabase.splitStatements(schema)) {
              await db.execute(statement);
            }
          },
        ),
      );
      Future<void> sql(String statement) => db.execute(statement);
      final hash = 'a' * 64, salt = 'b' * 32;
      await sql("INSERT INTO users (id, name, email, phone, role, password_hash, password_salt, password_iterations) VALUES "
          "(1, 'Cliente', 'cliente@quillaexpress.test', '900000001', 'cliente', '$hash', '$salt', 1), "
          "(2, 'Dueño', 'dueno@quillaexpress.test', '900000002', 'negocio', '$hash', '$salt', 1), "
          "(3, 'Repartidor', 'rep@quillaexpress.test', '900000003', 'repartidor', '$hash', '$salt', 1)");
      await sql("INSERT INTO categories (id, name) VALUES (1, 'Restaurante')");
      await sql('INSERT INTO businesses (id, owner_user_id, category_id, name, description, address, phone, '
          'delivery_min_minutes, delivery_max_minutes, delivery_fee_cents, latitude, longitude) VALUES '
          "(1, 2, 1, 'Fogón de Prueba', 'Comida de prueba del valle', 'Jr. Prueba 1', '900000002', 20, 30, 300, -12.86, -72.69)");
      await sql("UPDATE businesses SET status = 'aprobado' WHERE id = 1");
      await sql("INSERT INTO products (id, business_id, name, description, price_cents, max_per_order) VALUES "
          "(1, 1, 'Juane', 'Juane de gallina', 1500, 3)");
      await sql("INSERT INTO couriers (id, user_id, vehicle) VALUES (1, 3, 'bicicleta')");
      await sql("UPDATE couriers SET status = 'aprobado' WHERE id = 1");
      for (final id in [1080, 1081]) {
        await sql('INSERT INTO orders (id, customer_user_id, business_id, business_name, delivery_address, '
            'delivery_reference, subtotal_cents, delivery_fee_cents, total_cents, estimated_min_minutes, '
            'estimated_max_minutes, created_at, delivery_latitude, delivery_longitude) VALUES '
            "($id, 1, 1, 'Fogón de Prueba', 'Av. 1', 'Ref', 1500, 300, 1800, 20, 30, '2026-11-01 10:00:00', -12.87, -72.70)");
        await sql("INSERT INTO order_items (order_id, product_id, product_name, unit_price_cents, quantity) "
            "VALUES ($id, 1, 'Juane', 1500, 1)");
        await sql("INSERT INTO payments (order_id, method, amount_cents) VALUES ($id, 'yape_plin', 1800)");
        await sql("UPDATE orders SET status = 'listo', courier_id = 1 WHERE id = $id");
        await sql("UPDATE orders SET status = 'en_camino' WHERE id = $id");
      }
      await sql("UPDATE orders SET status = 'entregado' WHERE id = 1081");
      await db.close();
    });

    test('conserva los pedidos, sin posición real ni evidencia', () async {
      final database = await openTestDatabase(path: v4Path);
      final db = database.db;
      expect((await db.rawQuery('PRAGMA user_version')).first.values.first, AppDatabase.schemaVersion);

      final orders = await db.query('orders',
          columns: ['id', 'status', 'courier_id', 'courier_latitude', 'courier_longitude', 'courier_location_at'],
          orderBy: 'id');
      expect(orders, [
        {'id': 1080, 'status': 'en_camino', 'courier_id': 1, 'courier_latitude': null,
            'courier_longitude': null, 'courier_location_at': null},
        {'id': 1081, 'status': 'entregado', 'courier_id': 1, 'courier_latitude': null,
            'courier_longitude': null, 'courier_location_at': null},
      ]);
      expect(await db.query('order_items'), hasLength(2));
      expect(await db.query('payments'), hasLength(2));
      expect(await db.query('order_status_history'), isNotEmpty);
      expect(await db.query('delivery_evidence'), isEmpty);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect((await db.rawQuery('PRAGMA integrity_check')).first.values.first, 'ok');
      await database.close();
    });

    test('después de migrar valen las reglas de la posición y de la evidencia', () async {
      final database = await openTestDatabase(path: v4Path);
      final db = database.db;

      // La posición del repartidor se guarda con su hora...
      await db.update('orders', {
        'courier_latitude': -12.865, 'courier_longitude': -72.691, 'courier_location_at': '2026-11-01 10:20:00',
      }, where: 'id = 1080');
      // ...y las tres van juntas.
      await expectLater(db.update('orders', {'courier_location_at': null}, where: 'id = 1080'),
          throwsA(isA<DatabaseException>()));
      await expectLater(db.update('orders', {'courier_longitude': 200}, where: 'id = 1080'),
          throwsA(isA<DatabaseException>()));

      // La evidencia solo es de pedidos entregados y no cambia.
      await expectLater(db.insert('delivery_evidence', {'order_id': 1080}), throwsA(isA<DatabaseException>()));
      await db.insert('delivery_evidence', {
        'order_id': 1081, 'photo_path': 'evidencias/QX-1081.jpg', 'latitude': -12.87, 'longitude': -72.70,
        'taken_at': '2026-11-01 10:30:00',
      });
      await expectLater(db.update('delivery_evidence', {'photo_path': 'otra.jpg'}, where: 'order_id = 1081'),
          throwsA(isA<DatabaseException>()));
      await expectLater(db.insert('delivery_evidence', {'order_id': 1081}), throwsA(isA<DatabaseException>()),
          reason: 'una sola evidencia por pedido');

      // Borrar el pedido borra su evidencia (cascada).
      await db.delete('orders', where: 'id = 1081');
      expect(await db.query('delivery_evidence'), isEmpty);
      await database.close();
    });

    test('una base migrada tiene el mismo esquema que una nueva', () async {
      final migrated = await openTestDatabase(path: v4Path);
      final fresh = await openTestDatabase();
      Future<List<Object?>> columns(AppDatabase database, String table) async =>
          [for (final row in await database.db.rawQuery('PRAGMA table_info($table)')) row['name']];
      Future<List<Object?>> objects(AppDatabase database) async => [
            for (final row in await database.db.rawQuery(
                "SELECT type, name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name"))
              '${row['type']} ${row['name']}',
          ];

      expect(await columns(migrated, 'orders'), await columns(fresh, 'orders'));
      expect(await columns(migrated, 'delivery_evidence'), await columns(fresh, 'delivery_evidence'));
      expect(await objects(migrated), await objects(fresh), reason: 'mismas tablas, índices y triggers');
      await migrated.close();
      await fresh.close();
    });
  });
}
