# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

PassPersonal: a fully offline, encrypted personal vault app (Flutter, Android + iOS). No accounts, no server, **no recovery path by design** — a forgotten PIN with no biometric enrolled means the data is cryptographically gone. See README.md for the full security model.

## Commands

```sh
flutter pub get
flutter test                          # all unit tests (crypto, auth/lockout, DB, PDF export)
flutter test test/crypto_service_test.dart   # single test file
flutter run                           # needs a device/emulator
flutter build apk --debug
dart run build_runner build --delete-conflicting-outputs   # regenerate drift code after schema changes
flutter pub run flutter_launcher_icons                     # regenerate app icons from assets/logo.png after changing it
```

**Toolchain trap:** the `dart` on PATH is a stale Homebrew Dart (3.0.0-edge) that cannot build this project. Always use `flutter <cmd>` or the Flutter SDK's dart at `/Users/uchhasdewan/FLutterDev/flutter/bin/dart`. Android SDK/adb/emulator live under `~/Library/Android/sdk`. iOS builds are currently blocked (incomplete Xcode install), so iOS-side Swift changes can't be compiled/tested in this environment — review by inspection only.

## Critical invariants

- **SQLCipher via build hooks:** `pubspec.yaml` has a `hooks: user_defines: sqlite3: source: sqlcipher` section that makes the `sqlite3` package (v3+) compile SQLCipher instead of plain SQLite. Do not remove it. `VaultDatabase._openEncrypted` checks `PRAGMA cipher_version` and throws rather than silently falling back to unencrypted SQLite. (The old `sqlcipher_flutter_libs` package is EOL — do not re-add it.)
- **The DEK is never persisted in plaintext.** It exists only (1) wrapped by an Argon2id-derived key from the PIN (no PIN hash is stored — a wrong PIN surfaces as a GCM auth failure / `DecryptionFailedException`), and (2) as a copy in platform secure storage released only after a `local_auth` biometric success. In memory it is zeroed on lock via `CryptoService.wipe`.
- **Destroy-on-uninstall:** Android relies on `allowBackup=false` + `data_extraction_rules.xml` excluding everything. iOS Keychain survives uninstall, so `InstallGuard` wipes stale keys/DB when its sandbox marker file is missing — it must run before any key is read (it does, in `VaultSession._init`).
- Sensitive actions (reveal a masked field, export, destroy vault, toggling biometric) each require a **fresh** reauth via `lib/ui/reauth.dart` even while unlocked.

## Architecture

Key hierarchy: one random 256-bit DEK encrypts everything (AES-256-GCM); vault rows live in a SQLCipher drift database keyed by the DEK (`PRAGMA key = "x'<hex>'"`).

Session state machine (`lib/app/session.dart`): `VaultSession` (Riverpod Notifier) drives the whole app — `SessionLoading → SessionNeedsSetup | SessionLocked → SessionUnlocked(dek, db)`. `lib/main.dart` switches its `home:` on this state. `SessionUnlocked` holds the open `VaultDatabase`; `lock()` closes it and zeroes the DEK. `vaultItemsProvider` streams from the session's DB (empty stream when locked).

**Never `Navigator.push` a new top-level screen in response to a session-state transition.** `main.dart`'s `home:` switch only reaches routes it directly owns; a route pushed on top of it (e.g. from `SetupScreen`) permanently hides whatever `home:` becomes afterward, because Flutter doesn't rebuild already-materialized pushed routes when `home:` changes. Concretely: `SetupScreen` shows its post-setup onboarding step (`OnboardingScreen`) via **local widget state** (`_pendingDek`), not navigation — only after `OnboardingScreen`'s "continue" action calls `session.open(dek)` does the state machine take over and swap `home:` to `VaultScreen`. If you need another one-off screen between two session states, follow this same in-place pattern rather than pushing a route.

Settings (`lib/core/settings/app_settings.dart`) are a separate persistence track from vault data: `AppSettings` is serialized to JSON and stored via `KeyStore` in platform secure storage (not the SQLCipher DB), so it loads via `authServiceProvider.loadSettings()`/`settingsProvider` regardless of lock state — this is what lets theme mode and screenshot-blocking apply before the vault is ever unlocked. `main.dart` applies `themeMode` directly and uses `ref.listen(settingsProvider, ...)` to push `blockScreenshots` to native on every settings change (including the initial load).

Layers:
- `lib/core/crypto/crypto_service.dart` — pure-Dart DEK generation, Argon2id KDF (OWASP params), AES-GCM wrap/unwrap, `EncryptedBlob`/`PinWrappedDek` serialization.
- `lib/core/storage/` — `vault_database.dart` (drift + SQLCipher; table generates `VaultItemRow` via `@DataClassName` to avoid clashing with the `VaultItem` model; `schemaVersion` bumps require a `MigrationStrategy.onUpgrade` step, e.g. `m.addColumn(...)`, plus regenerating `vault_database.g.dart` via build_runner), `key_store.dart` (flutter_secure_storage wrapper, this-device-only accessibility), `install_guard.dart`.
- `lib/core/auth/auth_service.dart` — setup, PIN/biometric unlock, escalating lockout (`lockout_policy.dart`: 5 free attempts then 30s→1m→5m→15m→1h), opt-in wipe-after-N failures, change-PIN, `wipeEverything`. Returns sealed `PinUnlockResult` variants. Takes injectable `clock` and `deleteDb` for tests.
- `lib/app/` — Riverpod providers (`providers.dart`), `auto_lock.dart` (locks on background-elapsed and foreground idle; clears clipboard first).
- `lib/core/clipboard_service.dart` — copies via MethodChannel `org.agent47.pass_personal/clipboard` on Android (sets `EXTRA_IS_SENSITIVE` on API 33+), auto-clears only if the clipboard still holds our value.
- `lib/core/screenshot_guard.dart` — toggles OS screenshot/recording blocking via MethodChannel `org.agent47.pass_personal/security` (`AppSettings.blockScreenshots`, default on). Android enforces this for real (`FLAG_SECURE`); iOS can only hide the app-switcher preview.
- `lib/core/password_generator.dart` — CSPRNG password generation + a heuristic (length + character-class diversity) strength estimator; wired into `item_edit_screen.dart` for fields whose label looks password-like.
- `lib/core/export/pdf_exporter.dart` — syncfusion PDF; AES-256 password-protected by default, plain only past an explicit warning in `lib/ui/export_flow.dart`.
- `lib/ui/` — screens; `reauth.dart` is the shared gate (biometric if enrolled, else PIN dialog that zeroes the returned DEK immediately). `onboarding_screen.dart` is presentational-only (see the Navigator gotcha above) — `SetupScreen` owns all its state.

Platform specifics:
- `android/.../MainActivity.kt` — `FlutterFragmentActivity` (required by local_auth), hosts the clipboard MethodChannel and the security MethodChannel (`setScreenshotBlocking`). Sets `FLAG_SECURE` in `onCreate` as a secure-by-default before Dart settings load; Dart clears it shortly after if the user has disabled screenshot blocking.
- `ios/Runner/AppDelegate.swift` — blur cover over the window in the app switcher, gated by the same security channel (`screenshotBlockingEnabled`, default true).

## API-version gotchas (already fixed once; don't regress)

- `local_auth` 3.x: `authenticate(localizedReason:, biometricOnly:)` — no `options:` parameter.
- `flutter_secure_storage` 10.x: Apple option params are typed `AppleOptions` (there is no `IOSOptions`); test fakes must match.
- Test suite avoids slow Argon2id via a `_FastKdfCrypto` override and uses `NativeDatabase.memory()` for DB tests (host sqlite3 has no cipher — the cipher_version check only applies to the real app path).

## Testing on the Android emulator

No AVD boots automatically — `flutter doctor` / `flutter run` only see Android devices once one is running. Existing AVDs: `Nexus_6_API_28`, `Pixel_4_API_29`, `Pixel_API_35`; boot with `emulator -avd <name>`, then poll `adb shell getprop sys.boot_completed` until it returns `1`. First `flutter run` against a fresh AVD triggers Gradle auto-installing whatever SDK platform/build-tools version it targets (several minutes) — not a hang.

`FLAG_SECURE` makes `adb screencap` return black — that's the feature working, not a broken screen. Since screenshot blocking is a user setting (Settings → Privacy), the cleanest way to inspect the UI visually is to unlock the vault once and toggle it off from there, rather than editing `MainActivity.kt`. Drive/inspect UI with `adb shell uiautomator dump` and `adb shell input` instead of screenshots where possible; note this only reads native Android views — Flutter draws its own canvas, so widget text isn't visible to `uiautomator` unless semantics/accessibility is enabled. Debug-build app data can be pulled via `adb shell run-as org.agent47.pass_personal`. Simulate fingerprint with `adb -e emu finger touch 1`.

On a long-running emulator session, `adb shell input tap/text` events can silently queue up and land many seconds (or minutes) later instead of being dropped — a tap that appears to do nothing may just be delayed. If a sequence of taps stops having any visible effect, wait and re-screenshot before assuming the coordinates are wrong or the app is unresponsive.
