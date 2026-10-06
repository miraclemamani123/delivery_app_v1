// lib/core/utils/partner_validators.dart

/// Validaciones del registro de negocios y repartidores. Funciones puras:
/// devuelven null si el dato es válido, o el mensaje de error.
class PartnerValidators {
  static String? validateBusinessName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Ingresa el nombre del negocio';
    if (name.length < 3) return 'El nombre es muy corto';
    return null;
  }

  static String? validateDescription(String? value) {
    final description = value?.trim() ?? '';
    if (description.isEmpty) return 'Cuéntanos qué vende tu negocio';
    if (description.length < 10) return 'Escribe una descripción un poco más larga';
    return null;
  }

  static String? validateCategory(String? value) =>
      (value == null || value.isEmpty) ? 'Elige una categoría' : null;

  /// RUC opcional: si se escribe, 11 dígitos que empiezan con 10 o 20.
  static String? validateRuc(String? value) {
    final ruc = value?.trim() ?? '';
    if (ruc.isEmpty) return null;
    if (!RegExp(r'^(10|20)\d{9}$').hasMatch(ruc)) {
      return 'RUC de 11 dígitos que empieza con 10 o 20';
    }
    return null;
  }

  /// Placa en formato genérico de demostración: letras/números con un guion
  /// (ej. 0000-XX). No valida el formato oficial.
  static String? validatePlate(String? value) {
    final plate = value?.trim().toUpperCase() ?? '';
    if (plate.isEmpty) return 'Ingresa la placa de la moto';
    if (!RegExp(r'^[A-Z0-9]{2,4}-[A-Z0-9]{2,4}$').hasMatch(plate)) {
      return 'Formato de placa no válido (ej. 0000-XX)';
    }
    return null;
  }
}
