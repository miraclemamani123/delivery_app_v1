// test/session_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/models/session.dart';

void main() {
  test('empieza sin sesión', () {
    expect(Session().isLoggedIn, isFalse);
  });

  test('login con el usuario de ejemplo', () {
    final session = Session();
    expect(session.login('demo@quillaexpress.test', 'demo123'), isNull);
    expect(session.isLoggedIn, isTrue);
    expect(session.currentUser!.firstName, 'Usuario');
  });

  test('el correo no distingue mayúsculas ni espacios', () {
    final session = Session();
    expect(session.login('  DEMO@quillaexpress.test ', 'demo123'), isNull);
  });

  test('login con contraseña incorrecta devuelve error', () {
    final session = Session();
    expect(session.login('demo@quillaexpress.test', 'otra'), isNotNull);
    expect(session.isLoggedIn, isFalse);
  });

  test('registro inicia sesión y rechaza correos repetidos', () {
    final session = Session();
    final error = session.register(
      name: 'Ana Quispe',
      email: 'ana@correo.pe',
      phone: '900000001',
      password: 'secreto1',
    );
    expect(error, isNull);
    expect(session.currentUser!.firstName, 'Ana');

    session.logout();
    expect(session.isLoggedIn, isFalse);
    expect(session.login('ana@correo.pe', 'secreto1'), isNull);

    final repeated = session.register(
      name: 'Otra Ana',
      email: 'ANA@correo.pe',
      phone: '900000002',
      password: 'secreto2',
    );
    expect(repeated, isNotNull);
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
      final session = Session();
      expect(session.nextOrderId(), 'QX-1043');
      expect(session.nextOrderId(), 'QX-1044');
    });

    test('el pedido queda asociado al usuario con sesión', () {
      final session = Session()..login('demo@quillaexpress.test', 'demo123');
      session.addOrder(sampleOrder('QX-1043'));
      session.addOrder(sampleOrder('QX-1044'));

      // El más reciente primero.
      expect(session.currentUserOrders.map((order) => order.id), ['QX-1044', 'QX-1043']);
      expect(session.currentUserOrders.first.status, OrderStatus.enPreparacion);

      // Otro usuario no ve esos pedidos.
      session.logout();
      expect(session.currentUserOrders, isEmpty);
      session.register(name: 'Ana Quispe', email: 'ana@correo.pe', phone: '900000001', password: 'secreto1');
      expect(session.currentUserOrders, isEmpty);

      // Al volver a entrar, siguen ahí (en memoria).
      session.logout();
      session.login('demo@quillaexpress.test', 'demo123');
      expect(session.currentUserOrders.length, 2);
    });

    test('sin sesión no se registra ningún pedido', () {
      final session = Session()..addOrder(sampleOrder('QX-1043'));
      session.login('demo@quillaexpress.test', 'demo123');
      expect(session.currentUserOrders, isEmpty);
    });
  });
}
