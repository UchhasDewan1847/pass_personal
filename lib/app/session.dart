import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/crypto/crypto_service.dart';
import '../core/storage/vault_database.dart';
import 'providers.dart';

sealed class SessionState {
  const SessionState();
}

/// Startup: running the install guard and checking initialization.
class SessionLoading extends SessionState {
  const SessionLoading();
}

/// No vault exists yet — first run (or after a wipe).
class SessionNeedsSetup extends SessionState {
  const SessionNeedsSetup({this.afterWipe = false});
  final bool afterWipe;
}

/// Vault exists; waiting for PIN or biometric.
class SessionLocked extends SessionState {
  const SessionLocked();
}

/// Vault open. Holds the only plaintext copy of the DEK.
class SessionUnlocked extends SessionState {
  const SessionUnlocked(this.dek, this.db);
  final Uint8List dek;
  final VaultDatabase db;
}

class VaultSession extends Notifier<SessionState> {
  @override
  SessionState build() {
    Future.microtask(_init);
    return const SessionLoading();
  }

  Future<void> _init() async {
    // iOS: purge stale Keychain keys if the app was reinstalled.
    await ref.read(installGuardProvider).ensureFreshInstallSafety();
    final initialized = await ref.read(authServiceProvider).isInitialized();
    state = initialized ? const SessionLocked() : const SessionNeedsSetup();
  }

  /// Called with the DEK after successful setup or unlock.
  void open(Uint8List dek) {
    state = SessionUnlocked(dek, VaultDatabase.encrypted(dek));
  }

  /// Locks the vault: closes the database and zeroes the in-memory DEK.
  Future<void> lock() async {
    final current = state;
    if (current is! SessionUnlocked) return;
    state = const SessionLocked();
    await current.db.close();
    CryptoService.wipe(current.dek);
  }

  /// After the wipe policy fired or the user destroyed the vault.
  Future<void> onWiped() async {
    final current = state;
    if (current is SessionUnlocked) {
      await current.db.close();
      CryptoService.wipe(current.dek);
    }
    state = const SessionNeedsSetup(afterWipe: true);
  }
}

final sessionProvider =
    NotifierProvider<VaultSession, SessionState>(VaultSession.new);
