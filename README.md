# PassPersonal

A fully offline, encrypted personal vault for Android and iOS (Flutter).
Stores anything sensitive — logins, bank accounts, cards + PINs, NID/passport
numbers, notes — with no account, no server, and **no recovery path**.

## Security model

**Key hierarchy.** On first run a random 256-bit Data Encryption Key (DEK) is
generated. Every vault item lives in a SQLCipher database keyed by the DEK
(`lib/core/storage/vault_database.dart`). The DEK is never stored in
plaintext; it exists in two wrapped forms:

1. **PIN path** — an Argon2id-derived key (OWASP params: 19 MiB / t=2 / p=1)
   encrypts the DEK with AES-256-GCM (`lib/core/crypto/crypto_service.dart`).
   No hash of the PIN is stored; a wrong PIN is detected as a GCM
   authentication failure. Forgetting the PIN with no biometric enrolled
   means the data is cryptographically gone.
2. **Biometric path** — a copy of the DEK sits in platform secure storage
   (Android Keystore-backed / iOS Keychain, this-device-only, never synced),
   released only after a successful `local_auth` prompt.

**Destroyed on uninstall.** Everything lives in the app-private sandbox.
Android: `allowBackup=false` + `dataExtractionRules` exclude all data from
cloud backup and device transfer. iOS: the Keychain outlives uninstall, so
`InstallGuard` (`lib/core/storage/install_guard.dart`) detects a fresh
install via a sandbox marker file and wipes any stale keys before use.

**Hardening.**
- Escalating lockout after 5 failed unlocks (30s → 1m → 5m → 15m → 1h).
- Optional wipe-after-N-failures (off by default, Settings → Danger zone).
- `FLAG_SECURE` on Android (no screenshots / recording / switcher preview);
  blur cover in the iOS app switcher.
- Auto-lock after a configurable background/idle timeout; locking zeroes the
  in-memory DEK and clears the clipboard.
- Clipboard auto-clears after a timeout and is marked sensitive on
  Android 13+.
- Revealing a masked field and exporting both require a fresh
  fingerprint/PIN check.

**Export.** The whole vault can be exported to PDF (fingerprint-gated).
Default is AES-256 password-protected (password chosen at export time,
openable in any PDF reader); a plain PDF is available only past an explicit
warning.

## Development

```sh
flutter pub get
flutter test          # 28 unit tests: crypto, auth/lockout, DB, PDF export
flutter run           # needs a device/emulator
```

Regenerate drift code after schema changes:

```sh
dart run build_runner build --delete-conflicting-outputs
```

Note: `sqlite3` v3 builds SQLCipher via Dart build hooks — see the `hooks`
section in `pubspec.yaml`. If that section is removed, the database layer
refuses to open (it checks `PRAGMA cipher_version`) rather than silently
falling back to unencrypted SQLite.
