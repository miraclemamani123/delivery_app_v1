// lib/core/utils/payment_validators.dart

/// Validaciones del checkout. Son funciones puras (sin widgets), por eso
/// se pueden probar fácilmente en test/payment_validators_test.dart.
///
/// Los validadores devuelven null si el dato es válido, o el mensaje de error.
/// IMPORTANTE: los datos de tarjeta solo se validan; nunca se guardan ni se
/// imprimen.
class PaymentValidators {
  // ---------- Dirección de entrega ----------

  static String? validateAddress(String? value) {
    final address = value?.trim() ?? '';
    if (address.isEmpty) return 'Ingresa la dirección de entrega';
    if (address.length < 8) return 'Escribe una dirección más completa';
    return null;
  }

  static String? validateReference(String? value) {
    final reference = value?.trim() ?? '';
    if (reference.isEmpty) return 'Agrega una referencia (ej. frente a la plaza)';
    if (reference.length < 4) return 'La referencia es muy corta';
    return null;
  }

  /// Celular peruano: 9 dígitos y empieza con 9 (se permiten espacios).
  static String? validatePhone(String? value) {
    final phone = digitsOnly(value ?? '');
    if (phone.isEmpty) return 'Ingresa tu celular';
    if (!RegExp(r'^9\d{8}$').hasMatch(phone)) {
      return 'Debe tener 9 dígitos y empezar con 9';
    }
    return null;
  }

  // ---------- Efectivo ----------

  /// Convierte "50", "50.5", "50,50" o "S/ 50" en número. null si no se puede.
  static double? parseAmount(String? value) {
    final cleaned = (value ?? '').replaceAll('S/', '').replaceAll(',', '.').trim();
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  static String? validateCashAmount(String? value, double total) {
    if ((value ?? '').trim().isEmpty) return 'Ingresa con cuánto pagas';
    final amount = parseAmount(value);
    if (amount == null || amount <= 0) return 'Ingresa un monto válido';
    if (_toCents(amount) < _toCents(total)) {
      return 'Debe ser mayor o igual al total (S/ ${total.toStringAsFixed(2)})';
    }
    return null;
  }

  /// Vuelto que entrega el repartidor. Se calcula en céntimos para evitar
  /// errores de decimales (ej. 20 - 13.35 = 6.65 exacto).
  static double changeFor(double paid, double total) {
    final change = _toCents(paid) - _toCents(total);
    return change <= 0 ? 0 : change / 100;
  }

  static int _toCents(double amount) => (amount * 100).round();

  // ---------- Tarjeta (solo formato) ----------

  static String digitsOnly(String value) => value.replaceAll(RegExp(r'\D'), '');

  /// Algoritmo de Luhn: detecta números de tarjeta mal escritos.
  static bool passesLuhn(String digits) {
    var sum = 0;
    var doubleIt = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var digit = int.parse(digits[i]);
      if (doubleIt) {
        digit *= 2;
        if (digit > 9) digit -= 9;
      }
      sum += digit;
      doubleIt = !doubleIt;
    }
    return sum % 10 == 0;
  }

  static String? validateCardNumber(String? value) {
    final digits = digitsOnly(value ?? '');
    if (digits.isEmpty) return 'Ingresa el número de la tarjeta';
    if (digits.length < 13 || digits.length > 19 || !passesLuhn(digits)) {
      return 'Número de tarjeta no válido';
    }
    return null;
  }

  /// Vencimiento en formato MM/AA. La tarjeta vale hasta el último día de ese mes.
  static String? validateExpiry(String? value, {DateTime? now}) {
    final match = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(value?.trim() ?? '');
    if (match == null) return 'Usa el formato MM/AA';
    final month = int.parse(match.group(1)!);
    final year = 2000 + int.parse(match.group(2)!);
    if (month < 1 || month > 12) return 'Mes no válido';

    final today = now ?? DateTime.now();
    final firstDayAfterExpiry = DateTime(year, month + 1);
    if (!today.isBefore(firstDayAfterExpiry)) return 'La tarjeta está vencida';
    return null;
  }

  static String? validateCvv(String? value) {
    if (!RegExp(r'^\d{3,4}$').hasMatch(value?.trim() ?? '')) {
      return 'CVV de 3 o 4 dígitos';
    }
    return null;
  }

  static String? validateCardHolder(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Ingresa el nombre del titular';
    if (!RegExp(r"^[A-Za-zÁÉÍÓÚÜÑáéíóúüñ' ]{3,}$").hasMatch(name) || !name.contains(' ')) {
      return 'Escribe nombre y apellido como en la tarjeta';
    }
    return null;
  }
}
