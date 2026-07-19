import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Parameters for the Argon2id key derivation function.
///
/// Defaults follow the OWASP recommended configuration (m=19 MiB, t=2, p=1),
/// chosen so that unlocking stays under ~1s with the pure-Dart implementation
/// while still making offline brute force of a PIN/password expensive.
class KdfParams {
  const KdfParams({
    this.memoryKib = 19456,
    this.iterations = 2,
    this.parallelism = 1,
  });

  final int memoryKib;
  final int iterations;
  final int parallelism;

  Map<String, dynamic> toJson() => {
        'm': memoryKib,
        't': iterations,
        'p': parallelism,
      };

  factory KdfParams.fromJson(Map<String, dynamic> json) => KdfParams(
        memoryKib: json['m'] as int,
        iterations: json['t'] as int,
        parallelism: json['p'] as int,
      );
}

/// An AES-256-GCM ciphertext bundle: nonce + ciphertext + auth tag.
class EncryptedBlob {
  const EncryptedBlob({
    required this.nonce,
    required this.ciphertext,
    required this.mac,
  });

  final Uint8List nonce;
  final Uint8List ciphertext;
  final Uint8List mac;

  Uint8List toBytes() {
    final builder = BytesBuilder(copy: false)
      ..addByte(nonce.length)
      ..add(nonce)
      ..addByte(mac.length)
      ..add(mac)
      ..add(ciphertext);
    return builder.toBytes();
  }

  factory EncryptedBlob.fromBytes(Uint8List bytes) {
    var offset = 0;
    final nonceLen = bytes[offset++];
    final nonce = Uint8List.sublistView(bytes, offset, offset + nonceLen);
    offset += nonceLen;
    final macLen = bytes[offset++];
    final mac = Uint8List.sublistView(bytes, offset, offset + macLen);
    offset += macLen;
    final ciphertext = Uint8List.sublistView(bytes, offset);
    return EncryptedBlob(nonce: nonce, ciphertext: ciphertext, mac: mac);
  }

  String toBase64() => base64Encode(toBytes());

  factory EncryptedBlob.fromBase64(String encoded) =>
      EncryptedBlob.fromBytes(base64Decode(encoded));
}

/// The Data Encryption Key wrapped by a PIN-derived key, together with
/// everything needed to attempt an unwrap later (salt + KDF parameters).
class PinWrappedDek {
  const PinWrappedDek({
    required this.salt,
    required this.params,
    required this.blob,
  });

  final Uint8List salt;
  final KdfParams params;
  final EncryptedBlob blob;

  Map<String, dynamic> toJson() => {
        'salt': base64Encode(salt),
        'kdf': params.toJson(),
        'blob': blob.toBase64(),
      };

  factory PinWrappedDek.fromJson(Map<String, dynamic> json) => PinWrappedDek(
        salt: base64Decode(json['salt'] as String),
        params: KdfParams.fromJson(json['kdf'] as Map<String, dynamic>),
        blob: EncryptedBlob.fromBase64(json['blob'] as String),
      );
}

/// Thrown when decryption fails authentication — wrong key/PIN or tampered data.
class DecryptionFailedException implements Exception {
  const DecryptionFailedException();

  @override
  String toString() => 'DecryptionFailedException: wrong key or corrupted data';
}

/// Pure-Dart crypto core.
///
/// Key hierarchy: a single random 256-bit Data Encryption Key (DEK) encrypts
/// all vault data with AES-256-GCM. The DEK itself is never persisted in
/// plaintext — it is stored wrapped either by a key derived from the user's
/// PIN (Argon2id) or by platform secure storage behind a biometric gate.
class CryptoService {
  CryptoService()
      : _aesGcm = AesGcm.with256bits(),
        _random = Random.secure();

  final AesGcm _aesGcm;
  final Random _random;

  static const int keyLengthBytes = 32;
  static const int saltLengthBytes = 16;

  /// Generates a fresh random 256-bit DEK. Caller owns wiping it.
  Uint8List generateDek() => _randomBytes(keyLengthBytes);

  /// Generates a random Argon2id salt.
  Uint8List generateSalt() => _randomBytes(saltLengthBytes);

  /// Derives a 256-bit key-encryption-key from a PIN/password.
  Future<Uint8List> deriveKeyFromPin({
    required String pin,
    required Uint8List salt,
    KdfParams params = const KdfParams(),
  }) async {
    final argon2 = Argon2id(
      memory: params.memoryKib,
      iterations: params.iterations,
      parallelism: params.parallelism,
      hashLength: keyLengthBytes,
    );
    final secretKey = await argon2.deriveKeyFromPassword(
      password: pin,
      nonce: salt,
    );
    final bytes = Uint8List.fromList(await secretKey.extractBytes());
    secretKey.destroy();
    return bytes;
  }

  /// Wraps (encrypts) the DEK under a key derived from [pin].
  Future<PinWrappedDek> wrapDekWithPin({
    required Uint8List dek,
    required String pin,
    KdfParams params = const KdfParams(),
  }) async {
    final salt = generateSalt();
    final kek = await deriveKeyFromPin(pin: pin, salt: salt, params: params);
    try {
      final blob = await encrypt(dek, kek);
      return PinWrappedDek(salt: salt, params: params, blob: blob);
    } finally {
      wipe(kek);
    }
  }

  /// Attempts to unwrap the DEK with [pin].
  ///
  /// Throws [DecryptionFailedException] if the PIN is wrong or the stored
  /// blob was tampered with — there is no stored PIN hash to compare against;
  /// failing to authenticate the GCM tag *is* the wrong-PIN signal.
  Future<Uint8List> unwrapDekWithPin({
    required PinWrappedDek wrapped,
    required String pin,
  }) async {
    final kek = await deriveKeyFromPin(
      pin: pin,
      salt: wrapped.salt,
      params: wrapped.params,
    );
    try {
      return await decrypt(wrapped.blob, kek);
    } finally {
      wipe(kek);
    }
  }

  /// Encrypts [plaintext] with AES-256-GCM under [key]. A fresh random nonce
  /// is used per call.
  Future<EncryptedBlob> encrypt(List<int> plaintext, Uint8List key) async {
    final secretKey = SecretKey(key);
    final box = await _aesGcm.encrypt(plaintext, secretKey: secretKey);
    return EncryptedBlob(
      nonce: Uint8List.fromList(box.nonce),
      ciphertext: Uint8List.fromList(box.cipherText),
      mac: Uint8List.fromList(box.mac.bytes),
    );
  }

  /// Decrypts and authenticates [blob]; throws [DecryptionFailedException]
  /// on any authentication failure.
  Future<Uint8List> decrypt(EncryptedBlob blob, Uint8List key) async {
    final secretKey = SecretKey(key);
    try {
      final clear = await _aesGcm.decrypt(
        SecretBox(blob.ciphertext, nonce: blob.nonce, mac: Mac(blob.mac)),
        secretKey: secretKey,
      );
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const DecryptionFailedException();
    }
  }

  /// Convenience helpers for string payloads.
  Future<EncryptedBlob> encryptString(String plaintext, Uint8List key) =>
      encrypt(utf8.encode(plaintext), key);

  Future<String> decryptString(EncryptedBlob blob, Uint8List key) async {
    final bytes = await decrypt(blob, key);
    try {
      return utf8.decode(bytes);
    } finally {
      wipe(bytes);
    }
  }

  /// Best-effort zeroing of key material. Dart offers no guaranteed secure
  /// erase (the GC may have copied bytes), but overwriting shrinks the window
  /// during which plaintext keys sit in memory.
  static void wipe(Uint8List bytes) {
    bytes.fillRange(0, bytes.length, 0);
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }
}
