// test/session_test.dart
//
// Sesión: login y registro contra la base de datos (tabla users).

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/data/app_database.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/models/session.dart';
import 'package:app_delivey/models/user.dart';

import 'helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late Session session;

  setUp(() async {
    database = await openTestDatabase();
    session = Session(database);
  });
  tearDown(() => database.close());

  test('empieza sin sesión', () {
    expect(session.isLoggedIn, isFalse);
  });

  test('login con el usuario de ejemplo', () async {
    expect(await session.login('demo@quillaexpress.test', 'demo123'), isNull);
    expect(session.isLoggedIn, isTrue);
    expect(session.currentUser!.firstName, 'Usuario');
    expect(session.currentUser!.password, isNull, reason: 'la base nunca devuelve la clave');
  });

  test('el correo no distingue mayúsculas ni espacios', () async {
    expect(await session.login('  DEMO@quillaexpress.test ', 'demo123'), isNull);
  });

  test('login con contraseña incorrecta o correo inexistente devuelve error', () async {
    expect(await session.login('demo@quillaexpress.test', 'otra'), isNotNull);
    expect(await session.login('nadie@quillaexpress.test', 'demo123'), isNotNull);
    expect(session.isLoggedIn, isFalse);
  });

  test('las cuentas de los negocios de ejemplo también existen', () async {
    expect(await session.login('fogon@quillaexpress.test', 'demo123'), isNull);
    expect(session.currentUser!.role, UserRole.negocio);
  });

  test('registro guarda la cuenta en la base, inicia sesión y rechaza correos repetidos', () async {
    final error = await session.register(
      name: 'Ana Quispe',
      email: 'Ana@Correo.pe',
      phone: '900000001',
      password: 'secreto1',
    );
    expect(error, isNull);
    expect(session.currentUser!.firstName, 'Ana');
    expect(session.currentUser!.email, 'ana@correo.pe');

    final rows = await database.db.query('users', where: "email = 'ana@correo.pe'");
    expect(rows.single['password_hash'], isNot('secreto1'));

    // Otra sesión (como al volver a abrir la app) la encuentra en la base.
    final reopened = Session(database);
    expect(await reopened.login('ana@correo.pe', 'secreto1'), isNull);

    final repeated = await session.register(
      name: 'Otra Ana',
      email: 'ANA@correo.pe',
      phone: '900000002',
      password: 'secreto2',
    );
    expect(repeated, 'Ya existe una cuenta con ese correo');
  });

  test('si la base rechaza un dato, devuelve el mensaje y no inicia sesión', () async {
    final error = await session.register(
      name: 'Ana Quispe',
      email: 'ana@correo.pe',
      phone: '123', // la base exige 9 dígitos que empiezan con 9
      password: 'secreto1',
    );
    expect(error, isNotNull);
    expect(session.isLoggedIn, isFalse);
    expect(await database.db.query('users', where: "email = 'ana@correo.pe'"), isEmpty);
  });

  group('pedidos del usuario', () {
    Order sampleOrder(String id) => Order(
          id: id,
          businessName: 'Panadería Selva Dorada',
          date: '05/10/2026',
          items: const ['2 x Pan de Yuca'],
          total: 8.00,
          status: OrderStatus.enPreparacion,
          paymentMethod: PaymentMethod.efectivo,
        );

    test('los números de pedido son correlativos', () {
      expect(session.nextOrderId(), 'QX-1043');
      expect(session.nextOrderId(), 'QX-1044');
    });

    test('el pedido queda asociado al usuario con sesión', () async {
      await session.login('demo@quillaexpress.test', 'demo123');
      session.addOrder(sampleOrder('QX-1043'));
      session.addOrder(sampleOrder('QX-1044'));

      // El más reciente primero.
      expect(session.currentUserOrders.map((order) => order.id), ['QX-1044', 'QX-1043']);

      // Otro usuario no ve esos pedidos.
      session.logout();
      expect(session.currentUserOrders, isEmpty);
      await session.register(name: 'Ana Quispe', email: 'ana@correo.pe', phone: '900000001', password: 'secreto1');
      expect(session.currentUserOrders, isEmpty);

      session.logout();
      await session.login('demo@quillaexpress.test', 'demo123');
      expect(session.currentUserOrders.length, 2);
    });
  });

  group('roles', () {
    test('el registro crea clientes por defecto', () async {
      await session.register(name: 'Ana Quispe', email: 'ana@correo.test', phone: '900000001', password: 'secreto1');
      expect(session.currentUser!.role, UserRole.cliente);
    });

    test('el super admin nunca se crea desde el registro', () async {
      final error = await session.register(
        name: 'Intruso',
        email: 'intruso@correo.test',
        phone: '900000003',
        password: 'secreto1',
        role: UserRole.superadmin,
      );
      expect(error, isNotNull);
      expect(session.isLoggedIn, isFalse);
      expect(await database.db.query('users', where: "role = 'superadmin'"), hasLength(1));
    });

    test('la cuenta de super admin de ejemplo inicia sesión con su rol', () async {
      await session.login('admin@quillaexpress.test', 'admin123');
      expect(session.currentUser!.role, UserRole.superadmin);
    });
  });
}
