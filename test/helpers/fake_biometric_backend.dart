// test/helpers/fake_biometric_backend.dart
//
// Huella falsa para las pruebas: decide si el equipo la tiene y qué responde
// al pedirla (true, false o un error).

import 'package:local_auth/local_auth.dart';

import 'package:app_delivey/services/biometric_service.dart';

class FakeBiometricBackend implements BiometricBackend {
  @override
  bool isSupportedPlatform;
  bool deviceSupported;
  List<BiometricType> enrolled;

  /// Respuesta de authenticate; si [error] no es null, lo lanza.
  bool result;
  Object? error;

  final List<String> reasons = [];

  FakeBiometricBackend({
    this.isSupportedPlatform = true,
    this.deviceSupported = true,
    this.enrolled = const [BiometricType.fingerprint],
    this.result = true,
    this.error,
  });

  @override
  Future<bool> isDeviceSupported() async => deviceSupported;

  @override
  Future<List<BiometricType>> availableBiometrics() async => enrolled;

  @override
  Future<bool> authenticate(String reason) async {
    reasons.add(reason);
    if (error != null) throw error!;
    return result;
  }
}
