// test/auth_screens_test.dart
//
// Login y Registro desde la interfaz, contra la base de datos en memoria:
// los errores se muestran en pantalla y la app sigue funcionando.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/login_screen.dart';
import 'package:app_delivey/screens/register_screen.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(500, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    state = await openTestAppState();
    await tester.pumpWidget(QuillaExpressApp(state: state));
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(MaterialPageRoute(builder: (_) => screen));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String label, String text) =>
      tester.enterText(find.widgetWithText(TextFormField, label), text);

  group('login', () {
    testWidgets('clave incorrecta muestra el error y no inicia sesión', (tester) async {
      await open(tester, const LoginScreen());
      await fill(tester, 'Correo electrónico', 'demo@quillaexpress.test');
      await fill(tester, 'Contraseña', 'incorrecta');
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();

      expect(find.text('Correo o contraseña incorrectos'), findsOneWidget);
      expect(state.session.isLoggedIn, isFalse);
    });

    testWidgets('con la clave correcta inicia sesión y vuelve', (tester) async {
      await open(tester, const LoginScreen());
      await fill(tester, 'Correo electrónico', 'demo@quillaexpress.test');
      await fill(tester, 'Contraseña', 'demo123');
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();

      expect(state.session.currentUser?.email, 'demo@quillaexpress.test');
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.text('¡Hola, Usuario!'), findsOneWidget);
    });

    testWidgets('"Cuentas de prueba" muestra las 4 de siempre y las aprobadas', (tester) async {
      await open(tester, const LoginScreen());
      await tester.ensureVisible(find.text('Cuentas de prueba'));
      await tester.tap(find.text('Cuentas de prueba'));
      await tester.pumpAndSettle();

      for (final email in [
        'demo@quillaexpress.test',
        'admin@quillaexpress.test',
        'negocio@quillaexpress.test',
        'repartidor@quillaexpress.test',
        // Negocios y repartidor aprobados.
        'fogon@quillaexpress.test',
        'selvadorada@quillaexpress.test',
        'fruteria@quillaexpress.test',
        'farmacia@quillaexpress.test',
        'carlos@quillaexpress.test',
      ]) {
        expect(find.text(email), findsOneWidget);
      }
      expect(find.text('Negocio · Restaurante El Fogón Quillabambino · clave: demo123'), findsOneWidget);
      expect(find.text('Negocio · Juguería La Cocona Feliz · pendiente · clave: negocio123'), findsOneWidget);
      expect(find.text('Repartidor · pendiente · clave: repartidor123'), findsOneWidget);
    });

    testWidgets('un negocio suspendido sale de "Cuentas de prueba"', (tester) async {
      await open(tester, const LoginScreen());
      await tester.ensureVisible(find.text('Cuentas de prueba'));
      await tester.tap(find.text('Cuentas de prueba'));
      await tester.pumpAndSettle();
      expect(find.text('fogon@quillaexpress.test'), findsOneWidget);

      await state.partners.suspend('b1');
      await tester.pumpAndSettle();

      expect(find.text('fogon@quillaexpress.test'), findsNothing);
      expect(find.text('carlos@quillaexpress.test'), findsOneWidget);
    });
  });

  group('registro', () {
    Future<void> fillClient(WidgetTester tester, String email) async {
      await fill(tester, 'Nombre completo', 'Ana Quispe');
      await fill(tester, 'Celular', '900000001');
      await fill(tester, 'Correo electrónico', email);
      await fill(tester, 'Contraseña', 'secreto1');
      await fill(tester, 'Confirmar contraseña', 'secreto1');
      await tester.ensureVisible(find.text('Crear cuenta'));
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
    }

    testWidgets('crea la cuenta en la base', (tester) async {
      await open(tester, const RegisterScreen());
      await fillClient(tester, 'ana@correo.pe');

      expect(state.session.currentUser?.email, 'ana@correo.pe');
      final rows = await state.database.db.query('users', where: "email = 'ana@correo.pe'");
      expect(rows, hasLength(1));
    });

    testWidgets('un correo ya registrado muestra un mensaje claro', (tester) async {
      await open(tester, const RegisterScreen());
      await fillClient(tester, 'demo@quillaexpress.test');

      expect(find.text('Ya existe una cuenta con ese correo'), findsOneWidget);
      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(state.session.isLoggedIn, isFalse);
    });
  });
}
