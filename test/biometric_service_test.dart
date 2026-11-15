// test/biometric_service_test.dart
//
// Huella, rostro o PIN al confirmar el pago (Fase 6, Etapa 6), con una
// huella falsa: si confirma se paga; si falla o cancela, no; sin soporte el
// pago sigue como siempre.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/checkout_screen.dart';
import 'package:app_delivey/screens/order_success_screen.dart';
import 'package:app_delivey/screens/payment_processing_screen.dart';
import 'package:app_delivey/services/biometric_service.dart';

import 'helpers/fake_biometric_backend.dart';
import 'helpers/test_database.dart';

void main() {
  late FakeBiometricBackend huella;

  setUp(() => BiometricService.backend = huella = FakeBiometricBackend());

  group('BiometricService.confirmPayment', () {
    test('si confirma, se puede pagar y el mensaje dice el monto', () async {
      final result = await BiometricService.confirmPayment(40);
      expect(result.canPay, isTrue);
      expect(huella.reasons.single, 'Confirma el pago de S/ 40.00');
    });

    test('si no lo reconoce, no se paga', () async {
      huella.result = false;
      final result = await BiometricService.confirmPayment(40);
      expect(result.canPay, isFalse);
      expect(result.message, contains('No se realizó el pago'));
    });

    test('si cancela, no se paga y se avisa', () async {
      huella.error = const LocalAuthException(code: LocalAuthExceptionCode.userCanceled);
      final result = await BiometricService.confirmPayment(40);
      expect(result.canPay, isFalse);
      expect(result.message, 'Cancelaste la confirmación. No se realizó el pago.');
    });

    test('sin soporte no pide nada y el pago sigue', () async {
      for (final setup in <void Function()>[
        () => huella.isSupportedPlatform = false, // escritorio
        () => huella.deviceSupported = false, // celular sin lector ni bloqueo
        () => huella.enrolled = const [], // sin huellas registradas
      ]) {
        BiometricService.backend = huella = FakeBiometricBackend();
        setup();
        expect((await BiometricService.confirmPayment(40)).canPay, isTrue);
        expect(huella.reasons, isEmpty);
      }
    });

    test('si el plugin no existe (MissingPluginException) es como sin soporte', () async {
      BiometricService.backend = _ThrowingBackend(MissingPluginException());
      expect(await BiometricService.isAvailable(), isFalse);
      expect((await BiometricService.confirmPayment(40)).canPay, isTrue);
      BiometricService.backend = _ThrowingBackend(PlatformException(code: 'x'));
      expect((await BiometricService.confirmPayment(40)).canPay, isTrue);
    });

    test('cada error tiene un mensaje claro', () {
      for (final code in LocalAuthExceptionCode.values) {
        expect(BiometricService.message(code), isNotEmpty, reason: code.name);
      }
      expect(BiometricService.message(LocalAuthExceptionCode.noBiometricsEnrolled), contains('huellas'));
      expect(BiometricService.message(LocalAuthExceptionCode.temporaryLockout), contains('Demasiados intentos'));
      expect(BiometricService.message(LocalAuthExceptionCode.biometricLockout), contains('PIN'));
    });
  });

  group('checkout', () {
    late AppState state;

    Future<void> openCheckout(WidgetTester tester) async {
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      state = await openTestAppState();
      BiometricService.backend = huella; // openTestAppState lo deja sin huella
      await state.session.login('demo@quillaexpress.test', 'demo123');
      final panaderia = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b2');
      state.cart.add(panaderia.products.first, panaderia, quantity: 2);
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => const CheckoutScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, '¿Con cuánto pagas?'), '50');
      await tester.pump();
    }

    Future<void> pay(WidgetTester tester) async {
      final button = find.textContaining('Confirmar y pagar');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('con huella confirmada se registra el pago', (tester) async {
      await openCheckout(tester);
      final before = state.session.currentUserOrders.length;
      await pay(tester);
      await tester.pump(PaymentProcessingScreen.processingTime);
      await tester.pumpAndSettle();

      expect(huella.reasons.single, 'Confirma el pago de S/ ${state.session.currentUserOrders.first.total.toStringAsFixed(2)}');
      expect(find.byType(OrderSuccessScreen), findsOneWidget);
      expect(state.session.currentUserOrders.length, before + 1);
      await state.database.close();
    });

    testWidgets('si cancela la huella, no se paga y se avisa', (tester) async {
      huella.error = const LocalAuthException(code: LocalAuthExceptionCode.userCanceled);
      await openCheckout(tester);
      final before = state.session.currentUserOrders.length;
      await pay(tester);
      await tester.pumpAndSettle();

      expect(find.text('Cancelaste la confirmación. No se realizó el pago.'), findsOneWidget);
      expect(find.byType(CheckoutScreen), findsOneWidget, reason: 'sigue en el checkout');
      expect(state.session.currentUserOrders.length, before);
      expect(state.cart.isEmpty, isFalse, reason: 'el carrito queda igual');
      await state.database.close();
    });

    testWidgets('con demasiados intentos, no se paga y lo explica', (tester) async {
      huella.error = const LocalAuthException(code: LocalAuthExceptionCode.temporaryLockout);
      await openCheckout(tester);
      final before = state.session.currentUserOrders.length;
      await pay(tester);
      await tester.pumpAndSettle();

      expect(find.textContaining('Demasiados intentos fallidos'), findsOneWidget);
      expect(state.session.currentUserOrders.length, before);
      await state.database.close();
    });

    testWidgets('sin biometría registrada paga como siempre, sin pedir nada', (tester) async {
      huella.enrolled = const [];
      await openCheckout(tester);
      await pay(tester);
      await tester.pump(PaymentProcessingScreen.processingTime);
      await tester.pumpAndSettle();

      expect(huella.reasons, isEmpty);
      expect(find.byType(OrderSuccessScreen), findsOneWidget);
      await state.database.close();
    });
  });
}

class _ThrowingBackend implements BiometricBackend {
  final Object error;

  _ThrowingBackend(this.error);

  @override
  bool get isSupportedPlatform => true;

  @override
  Future<bool> isDeviceSupported() async => throw error;

  @override
  Future<List<BiometricType>> availableBiometrics() async => throw error;

  @override
  Future<bool> authenticate(String reason) async => throw error;
}
