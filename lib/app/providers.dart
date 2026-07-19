import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/auth_service.dart';
import '../core/auth/biometric_auth.dart';
import '../core/crypto/crypto_service.dart';
import '../core/storage/install_guard.dart';
import '../core/storage/key_store.dart';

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
