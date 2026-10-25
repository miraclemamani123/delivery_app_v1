// lib/core/utils/password_hasher.dart

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Hash y sal de una clave, listos para guardar en la tabla users.
typedef PasswordHash = ({String hash, String salt, int iterations});

/// Claves con PBKDF2-HMAC-SHA256 y una sal aleatoria por usuario.
/// Nunca se guarda la clave: solo el hash, la sal y las iteraciones.
class PasswordHasher {
  /// Iteraciones medidas para que un login tarde menos de 0,5 s en la
  /// máquina de desarrollo (modo debug). Ver docs/decisiones_bd.md.
  static const int defaultIterations = 100000;

  final int iterations;

  /// true: el cálculo corre en otro isolate y no congela la interfaz.
  /// Las pruebas usan false con pocas iteraciones, para ser rápidas.
  final bool useIsolate;

  const PasswordHasher({this.iterations = defaultIterations, this.useIsolate = true});

  /// Genera una sal nueva y el hash de [password].
  Future<PasswordHash> hash(String password) async {
    final salt = _randomSaltHex();
    final hash = await _run(password, salt, iterations);
    return (hash: hash, salt: salt, iterations: iterations);
  }

  /// true si [password] corresponde al hash guardado.
  Future<bool> verify(String password, {required String hash, required String salt, required int iterations}) async {
    final computed = await _run(password, salt, iterations);
    return _constantTimeEquals(computed, hash);
  }

  Future<String> _run(String password, String salt, int iterations) {
    if (!useIsolate) return Future.value(pbkdf2Hex(password, salt, iterations));
    return Isolate.run(() => pbkdf2Hex(password, salt, iterations));
  }

  /// PBKDF2-HMAC-SHA256 con una clave derivada de 32 bytes (un solo bloque),
  /// en hexadecimal (64 caracteres).
  static String pbkdf2Hex(String password, String saltHex, int iterations) {
    final hmac = Hmac(sha256, utf8.encode(password));
    final firstBlock = BytesBuilder()
      ..add(_hexToBytes(saltHex))
      ..add(const [0, 0, 0, 1]); // número de bloque (1)
    var u = hmac.convert(firstBlock.toBytes()).bytes;
    final result = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }
    return _bytesToHex(result);
  }

  static String _randomSaltHex() {
    final random = Random.secure();
    return _bytesToHex([for (var i = 0; i < 16; i++) random.nextInt(256)]);
  }

  static String _bytesToHex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  static List<int> _hexToBytes(String hex) => [
        for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16),
      ];

  /// Compara sin cortar en la primera diferencia (no revela cuánto coincide).
  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
