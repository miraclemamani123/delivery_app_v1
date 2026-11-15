// lib/services/biometric_service.dart

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Lo que la app necesita de la huella/rostro. La implementación real usa
/// local_auth; las pruebas ponen una falsa en [BiometricService.backend].
abstract class BiometricBackend {
  /// Solo Android e iOS (en Windows, local_auth usaría Windows Hello y podría
  /// pedir el PIN de la PC en plena presentación).
  bool get isSupportedPlatform;
  Future<bool> isDeviceSupported();
  Future<List<BiometricType>> availableBiometrics();

  /// true si confirmó su identidad; false si falló sin otro problema.
  /// Lanza LocalAuthException en los demás casos (canceló, bloqueo, etc.).
  Future<bool> authenticate(String reason);
}

/// Implementación real con el paquete local_auth.
class LocalAuthBackend implements BiometricBackend {
  LocalAuthBackend();

  final LocalAuthentication _auth = LocalAuthentication();

  @override
  bool get isSupportedPlatform =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> isDeviceSupported() => _auth.isDeviceSupported();

  @override
  Future<List<BiometricType>> availableBiometrics() => _auth.getAvailableBiometrics();

  @override
  Future<bool> authenticate(String reason) => _auth.authenticate(
        localizedReason: reason,
        // false: si la huella falla, se puede usar el PIN, patrón o clave del celular.
        biometricOnly: false,
        // Pide confirmar después de reconocer el rostro (es un pago).
        sensitiveTransaction: true,
        // Si la app pasa a segundo plano durante el diálogo, se vuelve a pedir.
        persistAcrossBackgrounding: true,
      );
}

/// Resultado de pedir la huella antes de pagar: si se puede pagar y, si
/// no, por qué (mensaje para mostrar).
typedef PaymentAuthResult = ({bool canPay, String? message});

/// Huella, rostro o PIN del celular para confirmar el pago.
///
/// Sin soporte (escritorio, celular sin biometría registrada, plugin que
/// falla) el pago sigue el flujo de siempre. Nunca cierra la app.
class BiometricService {
  /// Se reemplaza en las pruebas por uno falso.
  static BiometricBackend backend = LocalAuthBackend();

  const BiometricService._();

  /// true si este equipo pedirá la huella al pagar (hay hardware y al menos
  /// una huella o rostro registrado).
  static Future<bool> isAvailable() async {
    if (!backend.isSupportedPlatform) return false;
    try {
      if (!await backend.isDeviceSupported()) return false;
      return (await backend.availableBiometrics()).isNotEmpty;
    } catch (error) {
      // MissingPluginException, PlatformException, etc.: como sin soporte.
      debugPrint('BiometricService.isAvailable: $error');
      return false;
    }
  }

  /// Pide confirmar el pago de [amount] soles. Si no hay biometría, se puede
  /// pagar sin pedir nada. Si falla o cancela, no se paga y se dice por qué.
  static Future<PaymentAuthResult> confirmPayment(double amount) async {
    if (!await isAvailable()) return (canPay: true, message: null);
    try {
      final ok = await backend.authenticate('Confirma el pago de S/ ${amount.toStringAsFixed(2)}');
      return ok
          ? (canPay: true, message: null)
          : (canPay: false, message: 'No se pudo confirmar que eres tú. No se realizó el pago.');
    } on LocalAuthException catch (error) {
      return (canPay: false, message: message(error.code));
    } catch (error) {
      // Un fallo del plugin en pleno pago: por seguridad no se paga.
      debugPrint('BiometricService.confirmPayment: $error');
      return (canPay: false, message: 'No se pudo verificar tu identidad. Inténtalo de nuevo.');
    }
  }

  /// Mensaje claro para cada error de local_auth. Ninguno realiza el pago.
  static String message(LocalAuthExceptionCode code) => switch (code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled =>
          'Cancelaste la confirmación. No se realizó el pago.',
        LocalAuthExceptionCode.timeout => 'Se acabó el tiempo para confirmar. No se realizó el pago.',
        LocalAuthExceptionCode.noBiometricsEnrolled =>
          'No tienes huellas ni rostro registrados en el celular. Regístralos en Ajustes o usa el PIN.',
        LocalAuthExceptionCode.noCredentialsSet =>
          'Tu celular no tiene PIN, patrón ni huella. Configura uno en Ajustes → Seguridad para pagar.',
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
          'El lector de huella no está disponible ahora. Inténtalo de nuevo.',
        LocalAuthExceptionCode.temporaryLockout =>
          'Demasiados intentos fallidos. Espera unos segundos e inténtalo de nuevo.',
        LocalAuthExceptionCode.biometricLockout =>
          'La huella está bloqueada por demasiados intentos. Desbloquea el celular con tu PIN e inténtalo de nuevo.',
        LocalAuthExceptionCode.authInProgress => 'Ya hay una confirmación abierta. Termínala primero.',
        LocalAuthExceptionCode.userRequestedFallback =>
          'Elegiste otro método. Vuelve a intentar y usa el PIN del celular.',
        LocalAuthExceptionCode.uiUnavailable ||
        LocalAuthExceptionCode.deviceError ||
        LocalAuthExceptionCode.unknownError =>
          'No se pudo verificar tu identidad. Inténtalo de nuevo.',
      };
}
