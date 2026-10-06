// test/payment_validators_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/core/utils/payment_validators.dart';

void main() {
  group('efectivo', () {
    const total = 46.00;

    test('pide el monto y que sea un número válido', () {
      expect(PaymentValidators.validateCashAmount('', total), isNotNull);
      expect(PaymentValidators.validateCashAmount('abc', total), isNotNull);
      expect(PaymentValidators.validateCashAmount('0', total), isNotNull);
    });

    test('el monto debe ser mayor o igual al total', () {
      expect(PaymentValidators.validateCashAmount('45.99', total), isNotNull);
      expect(PaymentValidators.validateCashAmount('46', total), isNull);
      expect(PaymentValidators.validateCashAmount('50', total), isNull);
    });

    test('acepta coma decimal y el prefijo S/', () {
      expect(PaymentValidators.parseAmount('50,50'), 50.50);
      expect(PaymentValidators.parseAmount('S/ 20'), 20);
      expect(PaymentValidators.validateCashAmount('46,00', total), isNull);
    });
  });

  group('cálculo del vuelto', () {
    test('monto exacto: sin vuelto', () {
      expect(PaymentValidators.changeFor(46.00, 46.00), 0);
    });

    test('paga con un billete mayor', () {
      expect(PaymentValidators.changeFor(50, 46.00), 4.00);
      expect(PaymentValidators.changeFor(100, 41.50), 58.50);
    });

    test('sin errores de decimales', () {
      expect(PaymentValidators.changeFor(20, 13.35), 6.65);
      expect(PaymentValidators.changeFor(10, 9.90), 0.10);
    });

    test('nunca devuelve vuelto negativo', () {
      expect(PaymentValidators.changeFor(10, 20), 0);
    });
  });

  group('tarjeta (solo formato)', () {
    test('número: longitud y dígito verificador (Luhn)', () {
      expect(PaymentValidators.validateCardNumber('4111 1111 1111 1111'), isNull);
      expect(PaymentValidators.validateCardNumber('4111 1111 1111 1112'), isNotNull);
      expect(PaymentValidators.validateCardNumber('4111 1111'), isNotNull);
      expect(PaymentValidators.validateCardNumber(''), isNotNull);
    });

    test('vencimiento MM/AA, mes válido y no vencida', () {
      final now = DateTime(2026, 10, 5);
      expect(PaymentValidators.validateExpiry('12/28', now: now), isNull);
      expect(PaymentValidators.validateExpiry('10/26', now: now), isNull); // vale todo octubre
      expect(PaymentValidators.validateExpiry('09/26', now: now), isNotNull); // vencida
      expect(PaymentValidators.validateExpiry('13/28', now: now), isNotNull);
      expect(PaymentValidators.validateExpiry('1228', now: now), isNotNull);
    });

    test('CVV de 3 o 4 dígitos', () {
      expect(PaymentValidators.validateCvv('123'), isNull);
      expect(PaymentValidators.validateCvv('1234'), isNull);
      expect(PaymentValidators.validateCvv('12'), isNotNull);
      expect(PaymentValidators.validateCvv('12a'), isNotNull);
    });

    test('titular con nombre y apellido', () {
      expect(PaymentValidators.validateCardHolder('ANA QUISPE'), isNull);
      expect(PaymentValidators.validateCardHolder('Ana'), isNotNull);
      expect(PaymentValidators.validateCardHolder('Ana 123'), isNotNull);
    });
  });

  group('dirección de entrega', () {
    test('dirección y referencia obligatorias', () {
      expect(PaymentValidators.validateAddress('Jr. Espinar 312, Quillabamba'), isNull);
      expect(PaymentValidators.validateAddress('Jr. 1'), isNotNull);
      expect(PaymentValidators.validateReference('Frente a la plaza'), isNull);
      expect(PaymentValidators.validateReference(''), isNotNull);
    });

    test('celular peruano de 9 dígitos que empieza con 9', () {
      expect(PaymentValidators.validatePhone('900 000 000'), isNull);
      expect(PaymentValidators.validatePhone('800000000'), isNotNull);
      expect(PaymentValidators.validatePhone('90000000'), isNotNull);
    });
  });
}
