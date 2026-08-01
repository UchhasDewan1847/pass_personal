import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/auth_service.dart';
import '../core/auth/biometric_auth.dart';
import '../core/clipboard_service.dart';
import '../core/crypto/crypto_service.dart';
import '../core/model/vault_item.dart';
import '../core/screenshot_guard.dart';
import '../core/settings/app_settings.dart';
import '../core/storage/install_guard.dart';
import '../core/storage/key_store.dart';
import 'session.dart';

final cryptoProvider = Provider((_) => CryptoService());
final keyStoreProvider = Provider((_) => KeyStore());
final biometricAuthProvider = Provider((_) => BiometricAuth());
final installGuardProvider =
    Provider((ref) => InstallGuard(ref.watch(keyStoreProvider)));

final authServiceProvider = Provider(
  (ref) => AuthService(
    keyStore: ref.watch(keyStoreProvider),
    crypto: ref.watch(cryptoProvider),
    biometric: ref.watch(biometricAuthProvider),
  ),
);

final secureClipboardProvider = Provider((_) => SecureClipboard());
final screenshotGuardProvider = Provider((_) => ScreenshotGuard());

/// Live view of all vault items while unlocked; empty stream when locked.
final vaultItemsProvider = StreamProvider<List<VaultItem>>((ref) {
  final session = ref.watch(sessionProvider);
  if (session is! SessionUnlocked) return Stream.value(const []);
  return session.db.watchAll();
});

final settingsProvider = FutureProvider<AppSettings>(
  (ref) => ref.watch(authServiceProvider).loadSettings(),
);
