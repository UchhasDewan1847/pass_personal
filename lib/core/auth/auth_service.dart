import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../crypto/crypto_service.dart';
import '../settings/app_settings.dart';
import '../storage/key_store.dart';
import 'biometric_auth.dart';
import 'lockout_policy.dart';

sealed class PinUnlockResult {
  const PinUnlockResult();
}

class PinUnlocked extends PinUnlockResult {
  const PinUnlocked(this.dek);
  final Uint8List dek;
}

class PinWrong extends PinUnlockResult {
  const PinWrong({required this.failedAttempts, required this.lockout});
  final int failedAttempts;

  /// Cooldown now in force; zero if attempts are still free.
  final Duration lockout;
}

class PinLockedOut extends PinUnlockResult {
  const PinLockedOut(this.remaining);
  final Duration remaining;
}

/// The opt-in wipe-after-N-failures policy fired: the vault is gone.
class PinVaultWiped extends PinUnlockResult {
  const PinVaultWiped();
}

/// Orchestrates setup, unlock (PIN and biometric), lockout enforcement, and
/// the irreversible wipe. Holds no key material itself.
class AuthService {
  AuthService({
    required this.keyStore,
    required this.crypto,
    required this.biometric,
    DateTime Function()? clock,
    Future<void> Function()? deleteDb,
  })  : _now = clock ?? DateTime.now,
        _deleteDb = deleteDb ?? deleteVaultDbFile;

  final KeyStore keyStore;
  final CryptoService crypto;
  final BiometricAuth biometric;
  final DateTime Function() _now;
  final Future<void> Function() _deleteDb;

  Future<bool> isInitialized() => keyStore.isInitialized();

  /// First-run setup. Generates the DEK, wraps it under the chosen
  /// PIN/passphrase, optionally stores the biometric copy, and returns the
  /// plaintext DEK so the caller can open the vault immediately.
  Future<Uint8List> setUp({
    required String pin,
    required bool enableBiometric,
  }) async {
    final dek = crypto.generateDek();
    final wrapped = await crypto.wrapDekWithPin(dek: dek, pin: pin);
    await keyStore.savePinWrappedDek(wrapped);
    if (enableBiometric) {
      await keyStore.saveBiometricDek(dek);
    }
    await saveSettings(const AppSettings());
    return dek;
  }

  Future<AppSettings> loadSettings() async {
    final raw = await keyStore.loadSettingsJson();
    return raw == null ? const AppSettings() : AppSettings.fromJsonString(raw);
  }

  Future<void> saveSettings(AppSettings settings) =>
      keyStore.saveSettingsJson(settings.toJsonString());

  /// Current lockout remaining, for the unlock screen countdown.
  Future<Duration> lockoutRemaining() async {
    final s = await loadSettings();
    return LockoutPolicy.remaining(
      failedAttempts: s.failedAttempts,
      lastFailureAt: s.lastFailureAt,
      now: _now(),
    );
  }

  Future<PinUnlockResult> unlockWithPin(String pin) async {
    var settings = await loadSettings();
    final remaining = LockoutPolicy.remaining(
      failedAttempts: settings.failedAttempts,
      lastFailureAt: settings.lastFailureAt,
      now: _now(),
    );
    if (remaining > Duration.zero) {
      return PinLockedOut(remaining);
    }

    final wrapped = await keyStore.loadPinWrappedDek();
    if (wrapped == null) {
      throw StateError('Vault is not initialized');
    }

    try {
      final dek = await crypto.unwrapDekWithPin(wrapped: wrapped, pin: pin);
      await saveSettings(settings.copyWith(
        failedAttempts: 0,
        lastFailureAt: () => null,
      ));
      return PinUnlocked(dek);
    } on DecryptionFailedException {
      final failures = settings.failedAttempts + 1;
      final wipeAt = settings.wipeAfterFailedAttempts;
      if (wipeAt != null && failures >= wipeAt) {
        await wipeEverything();
        return const PinVaultWiped();
      }
      settings = settings.copyWith(
        failedAttempts: failures,
        lastFailureAt: () => _now(),
      );
      await saveSettings(settings);
      return PinWrong(
        failedAttempts: failures,
        lockout: LockoutPolicy.cooldownAfter(failures),
      );
    }
  }

  /// Biometric unlock: platform prompt, then release the stored DEK copy.
  /// Returns null if unavailable, not enrolled in-app, or the prompt failed.
  Future<Uint8List?> unlockWithBiometric() async {
    if (!await keyStore.biometricUnlockEnabled()) return null;
    final ok = await biometric.authenticate('Unlock your PassPersonal vault');
    if (!ok) return null;
    final dek = await keyStore.loadBiometricDek();
    if (dek != null) {
      // Successful unlock clears the failure counter.
      final settings = await loadSettings();
      await saveSettings(settings.copyWith(
        failedAttempts: 0,
        lastFailureAt: () => null,
      ));
    }
    return dek;
  }

  /// A fresh biometric check for sensitive in-session actions (reveal,
  /// export) — does not release keys, just confirms presence.
  Future<bool> confirmBiometric(String reason) async {
    if (await keyStore.biometricUnlockEnabled()) {
      return biometric.authenticate(reason);
    }
    return false;
  }

  /// Re-wraps the DEK under a new PIN. The DEK itself does not change, so
  /// existing data and the biometric copy stay valid. Verifies the old PIN
  /// first (subject to the usual lockout rules).
  Future<PinUnlockResult> changePin({
    required String oldPin,
    required String newPin,
  }) async {
    final result = await unlockWithPin(oldPin);
    if (result is! PinUnlocked) return result;
    try {
      final wrapped =
          await crypto.wrapDekWithPin(dek: result.dek, pin: newPin);
      await keyStore.savePinWrappedDek(wrapped);
      return result;
    } finally {
      CryptoService.wipe(result.dek);
    }
  }

  /// Point of no return: destroys every wrapped key and the database file.
  /// After this, no PIN, fingerprint, or forensic tool recovers the vault.
  Future<void> wipeEverything() async {
    await keyStore.wipeAll();
    await _deleteDb();
  }

  static Future<void> deleteVaultDbFile() async {
    final dir = await getApplicationSupportDirectory();
    final db = File(p.join(dir.path, 'vault.db'));
    if (await db.exists()) {
      await db.delete();
    }
  }
}
