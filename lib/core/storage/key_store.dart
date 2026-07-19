import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../crypto/crypto_service.dart';

/// Persists the two wrapped copies of the DEK.
///
/// - The PIN-wrapped copy is itself ciphertext (Argon2id + AES-GCM), stored
///   in platform secure storage as defense in depth.
/// - The biometric copy is the DEK stored in platform secure storage
///   (Android Keystore-encrypted / iOS Keychain, this-device-only). The app
///   only reads it after a successful `local_auth` biometric prompt.
///
/// Nothing here is sufficient to decrypt the vault without either the PIN or
/// passing the platform biometric check.
class KeyStore {
  KeyStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(
                // Never synced to iCloud Keychain; unavailable before first
                // device unlock after boot.
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;

  static const _pinWrappedDekKey = 'pin_wrapped_dek';
  static const _biometricDekKey = 'biometric_dek';
  static const _settingsKey = 'app_settings';

  Future<void> savePinWrappedDek(PinWrappedDek wrapped) => _storage.write(
        key: _pinWrappedDekKey,
        value: jsonEncode(wrapped.toJson()),
      );

  Future<PinWrappedDek?> loadPinWrappedDek() async {
    final raw = await _storage.read(key: _pinWrappedDekKey);
    if (raw == null) return null;
    return PinWrappedDek.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  /// Whether initial setup has completed on this install.
  Future<bool> isInitialized() async =>
      await _storage.read(key: _pinWrappedDekKey) != null;

  Future<void> saveBiometricDek(Uint8List dek) =>
      _storage.write(key: _biometricDekKey, value: base64Encode(dek));

  Future<Uint8List?> loadBiometricDek() async {
    final raw = await _storage.read(key: _biometricDekKey);
    if (raw == null) return null;
    return base64Decode(raw);
  }

  Future<bool> biometricUnlockEnabled() async =>
      await _storage.read(key: _biometricDekKey) != null;

  Future<void> disableBiometricUnlock() =>
      _storage.delete(key: _biometricDekKey);

  Future<void> saveSettingsJson(String json) =>
      _storage.write(key: _settingsKey, value: json);

  Future<String?> loadSettingsJson() => _storage.read(key: _settingsKey);

  /// Destroys every stored key. After this the vault database is
  /// permanently undecryptable — this IS the wipe primitive.
  Future<void> wipeAll() => _storage.deleteAll();
}
