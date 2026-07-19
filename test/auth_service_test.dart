import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pass_personal/core/auth/auth_service.dart';
import 'package:pass_personal/core/auth/biometric_auth.dart';
import 'package:pass_personal/core/auth/lockout_policy.dart';
import 'package:pass_personal/core/crypto/crypto_service.dart';
import 'package:pass_personal/core/storage/key_store.dart';

class FakeSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      data[key];

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      data.remove(key);

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      data.clear();
}

class FakeBiometric extends Fake implements BiometricAuth {
  bool available = true;
  bool nextResult = true;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async => nextResult;
}

void main() {
  late FakeSecureStorage storage;
  late FakeBiometric biometric;
  late DateTime now;
  late bool dbDeleted;
  late AuthService auth;

  setUp(() {
    storage = FakeSecureStorage();
    biometric = FakeBiometric();
    now = DateTime(2026, 7, 20, 12);
    dbDeleted = false;
    auth = AuthService(
      keyStore: KeyStore(storage),
      crypto: _FastKdfCrypto(),
      biometric: biometric,
      clock: () => now,
      deleteDb: () async => dbDeleted = true,
    );
  });

  group('setup + PIN unlock', () {
    test('setup then correct PIN returns the same DEK', () async {
      final dek = await auth.setUp(pin: '1234', enableBiometric: false);
      expect(await auth.isInitialized(), isTrue);

      final result = await auth.unlockWithPin('1234');
      expect(result, isA<PinUnlocked>());
      expect((result as PinUnlocked).dek, equals(dek));
    });

    test('wrong PIN increments failures; correct PIN resets them', () async {
      await auth.setUp(pin: '1234', enableBiometric: false);

      final wrong = await auth.unlockWithPin('9999');
      expect(wrong, isA<PinWrong>());
      expect((wrong as PinWrong).failedAttempts, 1);

      await auth.unlockWithPin('1234');
      final settings = await auth.loadSettings();
      expect(settings.failedAttempts, 0);
      expect(settings.lastFailureAt, isNull);
    });
  });

  group('lockout', () {
    test('kicks in after free attempts and blocks further tries', () async {
      await auth.setUp(pin: '1234', enableBiometric: false);

      for (var i = 0; i < LockoutPolicy.freeAttempts; i++) {
        now = now.add(const Duration(seconds: 1));
        await auth.unlockWithPin('0000');
      }

      // 5th failure imposes 30s; even the CORRECT pin is refused during it.
      final blocked = await auth.unlockWithPin('1234');
      expect(blocked, isA<PinLockedOut>());
      expect((blocked as PinLockedOut).remaining, const Duration(seconds: 30));

      now = now.add(const Duration(seconds: 31));
      expect(await auth.unlockWithPin('1234'), isA<PinUnlocked>());
    });

    test('cooldowns escalate to an hour', () {
      expect(LockoutPolicy.cooldownAfter(4), Duration.zero);
      expect(LockoutPolicy.cooldownAfter(5), const Duration(seconds: 30));
      expect(LockoutPolicy.cooldownAfter(8), const Duration(minutes: 15));
      expect(LockoutPolicy.cooldownAfter(20), const Duration(hours: 1));
    });
  });

  group('opt-in wipe policy', () {
    test('disabled by default: many failures never wipe', () async {
      await auth.setUp(pin: '1234', enableBiometric: false);
      for (var i = 0; i < 12; i++) {
        now = now.add(const Duration(hours: 2));
        final r = await auth.unlockWithPin('0000');
        expect(r, isNot(isA<PinVaultWiped>()));
      }
      expect(dbDeleted, isFalse);
      expect(await auth.isInitialized(), isTrue);
    });

    test('when enabled, Nth failure destroys keys and db', () async {
      await auth.setUp(pin: '1234', enableBiometric: false);
      final s = await auth.loadSettings();
      await auth.saveSettings(s.copyWith(wipeAfterFailedAttempts: () => 3));

      for (var i = 0; i < 2; i++) {
        now = now.add(const Duration(hours: 2));
        await auth.unlockWithPin('0000');
      }
      now = now.add(const Duration(hours: 2));
      final r = await auth.unlockWithPin('0000');

      expect(r, isA<PinVaultWiped>());
      expect(dbDeleted, isTrue);
      expect(storage.data, isEmpty);
      expect(await auth.isInitialized(), isFalse);
    });
  });

  group('biometric unlock', () {
    test('returns DEK only after successful prompt', () async {
      final dek = await auth.setUp(pin: '1234', enableBiometric: true);
      expect(await auth.unlockWithBiometric(), equals(dek));

      biometric.nextResult = false;
      expect(await auth.unlockWithBiometric(), isNull);
    });

    test('returns null when biometric copy was never stored', () async {
      await auth.setUp(pin: '1234', enableBiometric: false);
      expect(await auth.unlockWithBiometric(), isNull);
    });
  });
}

/// Production crypto with test-speed KDF parameters.
class _FastKdfCrypto extends CryptoService {
  static const _fast = KdfParams(memoryKib: 256, iterations: 1, parallelism: 1);

  @override
  Future<PinWrappedDek> wrapDekWithPin({
    required dek,
    required pin,
    KdfParams params = _fast,
  }) =>
      super.wrapDekWithPin(dek: dek, pin: pin, params: _fast);
}
