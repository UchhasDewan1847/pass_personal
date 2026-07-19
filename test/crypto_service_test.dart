import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pass_personal/core/crypto/crypto_service.dart';

void main() {
  final crypto = CryptoService();
  // Small KDF params so tests run fast; production uses the defaults.
  const testKdf = KdfParams(memoryKib: 256, iterations: 1, parallelism: 1);

  group('DEK generation', () {
    test('produces 32 random bytes, unique per call', () {
      final a = crypto.generateDek();
      final b = crypto.generateDek();
      expect(a.length, 32);
      expect(b.length, 32);
      expect(a, isNot(equals(b)));
    });
  });

  group('AES-256-GCM encrypt/decrypt', () {
    test('round-trips arbitrary bytes', () async {
      final key = crypto.generateDek();
      final plaintext = Uint8List.fromList(List.generate(1000, (i) => i % 256));
      final blob = await crypto.encrypt(plaintext, key);
      final decrypted = await crypto.decrypt(blob, key);
      expect(decrypted, equals(plaintext));
    });

    test('round-trips strings with unicode', () async {
      final key = crypto.generateDek();
      const secret = 'পাসওয়ার্ড: hunter2 🔐 কার্ড 1234-5678';
      final blob = await crypto.encryptString(secret, key);
      expect(await crypto.decryptString(blob, key), secret);
    });

    test('uses a fresh nonce per encryption', () async {
      final key = crypto.generateDek();
      final a = await crypto.encrypt([1, 2, 3], key);
      final b = await crypto.encrypt([1, 2, 3], key);
      expect(a.nonce, isNot(equals(b.nonce)));
      expect(a.ciphertext, isNot(equals(b.ciphertext)));
    });

    test('fails with the wrong key', () async {
      final blob = await crypto.encrypt([1, 2, 3], crypto.generateDek());
      expect(
        () => crypto.decrypt(blob, crypto.generateDek()),
        throwsA(isA<DecryptionFailedException>()),
      );
    });

    test('fails when ciphertext is tampered with', () async {
      final key = crypto.generateDek();
      final blob = await crypto.encryptString('secret', key);
      final tampered = EncryptedBlob(
        nonce: blob.nonce,
        ciphertext: Uint8List.fromList(blob.ciphertext)..[0] ^= 0xFF,
        mac: blob.mac,
      );
      expect(
        () => crypto.decrypt(tampered, key),
        throwsA(isA<DecryptionFailedException>()),
      );
    });

    test('blob survives bytes/base64 serialization', () async {
      final key = crypto.generateDek();
      final blob = await crypto.encryptString('serialize me', key);
      final restored = EncryptedBlob.fromBase64(blob.toBase64());
      expect(await crypto.decryptString(restored, key), 'serialize me');
    });
  });

  group('PIN wrap/unwrap (Argon2id)', () {
    test('correct PIN unwraps the DEK', () async {
      final dek = crypto.generateDek();
      final wrapped = await crypto.wrapDekWithPin(
        dek: dek,
        pin: '4711',
        params: testKdf,
      );
      final unwrapped =
          await crypto.unwrapDekWithPin(wrapped: wrapped, pin: '4711');
      expect(unwrapped, equals(dek));
    });

    test('wrong PIN throws — no recovery path', () async {
      final wrapped = await crypto.wrapDekWithPin(
        dek: crypto.generateDek(),
        pin: '4711',
        params: testKdf,
      );
      expect(
        () => crypto.unwrapDekWithPin(wrapped: wrapped, pin: '4712'),
        throwsA(isA<DecryptionFailedException>()),
      );
    });

    test('same PIN yields different wrapping each time (random salt)', () async {
      final dek = crypto.generateDek();
      final a = await crypto.wrapDekWithPin(dek: dek, pin: '1', params: testKdf);
      final b = await crypto.wrapDekWithPin(dek: dek, pin: '1', params: testKdf);
      expect(a.salt, isNot(equals(b.salt)));
      expect(a.blob.ciphertext, isNot(equals(b.blob.ciphertext)));
    });

    test('wrapped DEK survives JSON round-trip', () async {
      final dek = crypto.generateDek();
      final wrapped = await crypto.wrapDekWithPin(
        dek: dek,
        pin: 'correct horse',
        params: testKdf,
      );
      final restored = PinWrappedDek.fromJson(
        jsonDecode(jsonEncode(wrapped.toJson())) as Map<String, dynamic>,
      );
      final unwrapped = await crypto.unwrapDekWithPin(
        wrapped: restored,
        pin: 'correct horse',
      );
      expect(unwrapped, equals(dek));
    });
  });

  test('wipe zeroes key material', () {
    final key = crypto.generateDek();
    CryptoService.wipe(key);
    expect(key.every((b) => b == 0), isTrue);
  });
}
