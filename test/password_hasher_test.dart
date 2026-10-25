// test/password_hasher_test.dart
//
// PBKDF2-HMAC-SHA256: resultado igual al de una implementación de referencia
// (hashlib.pbkdf2_hmac de Python) y verificación de claves.

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/core/utils/password_hasher.dart';

void main() {
  test('coincide con la implementación de referencia', () {
    // python3 -c "import hashlib; print(hashlib.pbkdf2_hmac('sha256', b'demo123',
    //   bytes.fromhex('00112233445566778899aabbccddeeff'), 1000).hex())"
    expect(
      PasswordHasher.pbkdf2Hex('demo123', '00112233445566778899aabbccddeeff', 1000),
      'c1bdba98023fef901da0afe61295873a6e76f521fc2d991e9a071a698d1efe2d',
    );
  });

  test('cada hash usa una sal distinta y se verifica con ella', () async {
    const hasher = PasswordHasher(iterations: 10, useIsolate: false);
    final first = await hasher.hash('secreto1');
    final second = await hasher.hash('secreto1');

    expect(first.salt, isNot(second.salt));
    expect(first.hash, isNot(second.hash));
    expect(first.hash.length, 64);
    expect(first.iterations, 10);

    expect(await hasher.verify('secreto1', hash: first.hash, salt: first.salt, iterations: 10), isTrue);
    expect(await hasher.verify('secreto2', hash: first.hash, salt: first.salt, iterations: 10), isFalse);
  });

  test('en otro isolate da el mismo resultado', () async {
    const hasher = PasswordHasher(iterations: 10);
    final hashed = await hasher.hash('secreto1');
    expect(PasswordHasher.pbkdf2Hex('secreto1', hashed.salt, 10), hashed.hash);
  });
}
