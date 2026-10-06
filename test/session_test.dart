// test/session_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/models/session.dart';

void main() {
  test('empieza sin sesión', () {
    expect(Session().isLoggedIn, isFalse);
  });

  test('login con el usuario de ejemplo', () {
    final session = Session();
    expect(session.login('demo@quillaexpress.pe', 'demo123'), isNull);
    expect(session.isLoggedIn, isTrue);
    expect(session.currentUser!.firstName, 'Usuario');
  });

  test('el correo no distingue mayúsculas ni espacios', () {
    final session = Session();
    expect(session.login('  DEMO@quillaexpress.pe ', 'demo123'), isNull);
  });

  test('login con contraseña incorrecta devuelve error', () {
    final session = Session();
    expect(session.login('demo@quillaexpress.pe', 'otra'), isNotNull);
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
}
