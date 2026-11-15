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
      'businesses', 'categories', 'couriers', 'delivery_evidence', 'favorites', 'order_items',
      'order_status_history', 'orders', 'payments', 'products', 'refunds', 'users',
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

  group('cola de repartidores y reembolsos (esquema v4)', () {
    /// Crea un pedido pagado del Fogón (b1) y devuelve su número.
    Future<int> paidOrder({String method = 'yape_plin'}) async {
      final db = database.db;
      final business = (await db.query('businesses', where: 'id = 1')).single;
      final product = (await db.query('products', where: 'business_id = 1', orderBy: 'id', limit: 1)).single;
      final price = product['price_cents'] as int;
      final fee = business['delivery_fee_cents'] as int;
      final id = await db.insert('orders', {
        'customer_user_id': 1, 'business_id': 1, 'business_name': business['name'],
        'delivery_address': 'Av. 1', 'delivery_reference': 'Ref', 'subtotal_cents': price,
        'delivery_fee_cents': fee, 'total_cents': price + fee,
        'estimated_min_minutes': 30, 'estimated_max_minutes': 40,
      });
      await db.insert('order_items', {
        'order_id': id, 'product_id': product['id'], 'product_name': product['name'],
        'unit_price_cents': price, 'quantity': 1,
      });
      await db.insert('payments', {
        'order_id': id, 'method': method, 'amount_cents': price + fee,
        if (method == 'efectivo') ...{'cash_given_cents': price + fee, 'change_cents': 0},
      });
      return id;
    }

    Future<String> rejection(Future<Object?> action) async {
      try {
        await action;
      } catch (error) {
        return DbErrors.message(error);
      }
      fail('la base debió rechazarlo');
    }

    test('un pedido listo puede esperar en cola sin repartidor, pero no salir sin él', () async {
      final id = await paidOrder();
      await database.db.update('orders', {'status': 'listo'}, where: 'id = ?', whereArgs: [id]);
      expect(
        await rejection(database.db.update('orders', {'status': 'en_camino'}, where: 'id = ?', whereArgs: [id])),
        'Algún dato no es válido. Revísalo e inténtalo de nuevo.',
      );
    });

    test('un repartidor lleva como máximo 2 pedidos a la vez', () async {
      // Carlos (r1) ya lleva el QX-1042 en camino.
      final first = await paidOrder(), second = await paidOrder();
      await database.db.update('orders', {'status': 'listo', 'courier_id': 1}, where: 'id = ?', whereArgs: [first]);
      expect(
        await rejection(database.db
            .update('orders', {'status': 'listo', 'courier_id': 1}, where: 'id = ?', whereArgs: [second])),
        'El repartidor ya lleva el máximo de pedidos a la vez',
      );
    });

    test('solo recibe pedidos si está disponible, y un pedido asignado no cambia de repartidor', () async {
      final id = await paidOrder();
      await database.db.update('couriers', {'available': 0}, where: 'id = 1');
      expect(
        await rejection(
            database.db.update('orders', {'status': 'listo', 'courier_id': 1}, where: 'id = ?', whereArgs: [id])),
        'El repartidor no está disponible',
      );
      expect(
        await rejection(database.db.update('orders', {'courier_id': null}, where: 'id = 1042')),
        'Un pedido asignado no cambia de repartidor',
      );
    });

    test('al cancelar un pedido pagado con Yape/Plin o tarjeta se crea su reembolso', () async {
      // El cancelado de ejemplo (QX-1031, con tarjeta) ya tiene el suyo.
      final sample = await database.db.query('refunds', where: 'order_id = 1031');
      expect(sample.single['amount_cents'], 1000);
      expect(sample.single['refunded_at'], '2026-09-20 12:10:00');

      final yape = await paidOrder(), cash = await paidOrder(method: 'efectivo');
      for (final id in [yape, cash]) {
        await database.db.update('orders', {'status': 'cancelado'}, where: 'id = ?', whereArgs: [id]);
      }
      final refunds = await database.db.query('refunds', where: 'order_id IN (?, ?)', whereArgs: [yape, cash]);
      expect(refunds.map((row) => row['order_id']), [yape], reason: 'en efectivo no se cobró nada');
    });

    test('la base no deja reembolsos a mano que no correspondan', () async {
      final active = await paidOrder();
      expect(
        await rejection(database.db.insert('refunds', {'order_id': active, 'amount_cents': 100})),
        'Solo se reembolsa un pedido cancelado',
      );
      expect(
        await rejection(database.db.update('refunds', {'amount_cents': 1}, where: 'order_id = 1031')),
        'Un reembolso registrado no se modifica',
      );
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
