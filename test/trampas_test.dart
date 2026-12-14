// test/trampas_test.dart
//
// "El tramposo": alguien que se salta la app y escribe directo en la base
// (una app modificada, un script, un editor de SQLite). La app valida para
// AYUDAR al usuario; la base (CHECK y triggers) valida para PROTEGER los
// datos. En QuillaExpress la base cumple el papel del "servidor que no
// confía": cada trampa debe rechazarse aunque la app no intervenga.
//
// Patrón de cada prueba: Preparar · Actuar (la trampa) · Verificar (que la
// base la rechace con su mensaje y que no quede guardada).

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:app_delivey/core/constants/app_limits.dart';
import 'package:app_delivey/data/app_database.dart';

import 'helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late Database db;

  // Datos de ejemplo: Usuario Demo (cliente, id 1), El Fogón (b1, aprobado),
  // Juguería (b5, pendiente). Productos del Fogón: p1 y p2 (máx. 3) y p3
  // (máx. 6). p4 es de la Panadería (b2). Carlos es el repartidor r1.
  const demo = 1, fogon = 1, juguera = 5;

  setUp(() async {
    database = await openTestDatabase();
    db = database.db;
  });

  tearDown(() => database.close());

  Future<Map<String, Object?>> row(String table, int id) async =>
      (await db.query(table, where: 'id = ?', whereArgs: [id])).single;

  /// Un pedido nuevo del Fogón, con los datos correctos salvo lo que se
  /// cambie en [overrides]. Devuelve su número.
  Future<int> newOrder({Map<String, Object?> overrides = const {}, int subtotal = 1000}) async {
    final business = await row('businesses', fogon);
    final fee = business['delivery_fee_cents'] as int;
    return db.insert('orders', {
      'customer_user_id': demo,
      'business_id': fogon,
      'business_name': business['name'],
      'delivery_address': 'Jr. Ficticio 123',
      'delivery_reference': 'Puerta verde',
      'subtotal_cents': subtotal,
      'delivery_fee_cents': fee,
      'total_cents': subtotal + fee,
      'estimated_min_minutes': 30,
      'estimated_max_minutes': 40,
      ...overrides,
    });
  }

  /// Agrega [quantity] unidades del producto con su nombre y precio reales,
  /// salvo lo que se cambie en [overrides].
  Future<int> addItem(int orderId, int productId, int quantity, {Map<String, Object?> overrides = const {}}) async {
    final product = await row('products', productId);
    return db.insert('order_items', {
      'order_id': orderId,
      'product_id': productId,
      'product_name': product['name'],
      'unit_price_cents': product['price_cents'],
      'quantity': quantity,
      ...overrides,
    });
  }

  /// Ejecuta la trampa y devuelve el mensaje con que la base la rechazó.
  /// Si la base la aceptó, la prueba falla.
  Future<String> rejected(Future<Object?> Function() trap) async {
    try {
      await trap();
    } catch (error) {
      return DbErrors.message(error);
    }
    fail('La base aceptó la trampa: debió rechazarla');
  }

  /// Mensaje de un CHECK (la base no dice cuál falló).
  const invalidData = 'Algún dato no es válido. Revísalo e inténtalo de nuevo.';

  group('al crear un pedido', () {
    test('no se puede bajar el precio de un producto', () async {
      final order = await newOrder();

      final error = await rejected(() => addItem(order, 3, 1, overrides: {'unit_price_cents': 1}));

      expect(error, 'El nombre o el precio no coinciden con el producto');
      expect(await db.query('order_items', where: 'order_id = ?', whereArgs: [order]), isEmpty);
    });

    test('no se puede poner envío gratis', () async {
      final error = await rejected(() => newOrder(overrides: {'delivery_fee_cents': 0, 'total_cents': 1000}));

      expect(error, 'El costo de envío no coincide con el del negocio');
    });

    test('el total debe ser subtotal + envío', () async {
      final error = await rejected(() => newOrder(overrides: {'total_cents': 1}));

      expect(error, invalidData);
    });

    test('un pedido no nace "entregado"', () async {
      final error = await rejected(() => newOrder(overrides: {'status': 'entregado', 'courier_id': 1}));

      expect(error, 'Un pedido nuevo empieza en preparación');
    });

    test('no se puede pedir a un negocio que no está aprobado', () async {
      final error = await rejected(() => newOrder(overrides: {'business_id': juguera}));

      expect(error, 'Este negocio no está disponible para pedidos');
    });

    test('no se mezclan productos de otro negocio', () async {
      final order = await newOrder();

      final error = await rejected(() => addItem(order, 4, 1)); // p4 es de la Panadería

      expect(error, 'Un pedido solo puede tener productos de un mismo negocio');
    });
  });

  group('valores límite (regla del docente)', () {
    test('máximo por producto: 6 sí, 7 no', () async {
      final order = await newOrder();
      expect((await row('products', 3))['max_per_order'], 6);

      await addItem(order, 3, 6); // justo en el borde: se acepta
      final other = await newOrder();
      final error = await rejected(() => addItem(other, 3, 7)); // uno más: se rechaza

      expect(error, 'Se superó el máximo de unidades de este producto por pedido');
    });

    test('pedido completo: ${AppLimits.maxPerOrder} unidades sí, ${AppLimits.maxPerOrder + 1} no', () async {
      final order = await newOrder();
      await addItem(order, 3, 6);
      await addItem(order, 1, 3);
      await addItem(order, 2, 1); // 6 + 3 + 1 = 10: justo en el borde

      final error = await rejected(() => addItem(order, 11, 1)); // la unidad 11

      expect(error, 'Un pedido no puede tener más de ${AppLimits.maxPerOrder} unidades');
      final units = await db.rawQuery('SELECT SUM(quantity) AS units FROM order_items WHERE order_id = ?', [order]);
      expect(units.single['units'], AppLimits.maxPerOrder);
    });
  });

  group('al pagar', () {
    test('no se paga menos que el total', () async {
      final order = await newOrder(subtotal: 1800);
      await addItem(order, 1, 1); // Chicharrón: S/ 18.00

      final error = await rejected(() => db.insert('payments', {'order_id': order, 'method': 'yape_plin', 'amount_cents': 100}));

      expect(error, 'El monto del pago no coincide con el total del pedido');
    });

    test('el subtotal debe coincidir con los productos', () async {
      final order = await newOrder(subtotal: 100); // dice S/ 1.00…
      await addItem(order, 1, 1); // …pero el chicharrón cuesta S/ 18.00
      final total = (await row('orders', order))['total_cents'];

      final error = await rejected(
        () => db.insert('payments', {'order_id': order, 'method': 'yape_plin', 'amount_cents': total}),
      );

      expect(error, 'El subtotal del pedido no coincide con sus productos');
    });

    test('el vuelto en efectivo lo calcula bien o no se guarda', () async {
      final order = await newOrder(subtotal: 1800);
      await addItem(order, 1, 1);
      final total = (await row('orders', order))['total_cents'] as int;

      final error = await rejected(() => db.insert('payments', {
            'order_id': order,
            'method': 'efectivo',
            'amount_cents': total,
            'cash_given_cents': total + 1000,
            'change_cents': 5000, // el vuelto correcto es 1000
          }));

      expect(error, invalidData);
    });

    test('un pedido pagado ya no cambia su total', () async {
      // QX-1042 es un pedido de ejemplo ya pagado.
      final error = await rejected(() => db.update('orders', {'total_cents': 1}, where: 'id = 1042'));

      expect(error, 'Los datos de un pedido confirmado no se modifican');
    });
  });

  group('después de pagar', () {
    test('no se salta estados: de "en preparación" a "entregado"', () async {
      final order = await newOrder();

      final error = await rejected(
        () => db.update('orders', {'status': 'entregado'}, where: 'id = ?', whereArgs: [order]),
      );

      expect(error, 'Cambio de estado no permitido para este pedido');
      expect((await row('orders', order))['status'], 'en_preparacion');
    });

    test('no hay evidencia de entrega de un pedido sin entregar', () async {
      final order = await newOrder();

      final error = await rejected(() => db.insert('delivery_evidence', {'order_id': order, 'photo_path': 'x.jpg'}));

      expect(error, 'La evidencia solo se guarda para un pedido entregado');
    });
  });

  group('cuentas', () {
    test('una clave en texto plano no se guarda', () async {
      final error = await rejected(() => db.insert('users', {
            'name': 'Tramposo',
            'email': 'tramposo@quillaexpress.test',
            'phone': '900000099',
            'password_hash': 'demo123', // debe ser un hash PBKDF2 de 64 caracteres
            'password_salt': '0' * 32,
            'password_iterations': 1,
          }));

      expect(error, invalidData);
    });

    test('un negocio no se vuelve cliente para comprar', () async {
      final owner = await db.query('businesses', columns: ['owner_user_id'], where: 'id = ?', whereArgs: [fogon]);

      final error = await rejected(
        () => db.update('users', {'role': 'cliente'}, where: 'id = ?', whereArgs: [owner.single['owner_user_id']]),
      );

      expect(error, 'No se puede cambiar el rol de una cuenta con solicitud registrada');
    });
  });
}
