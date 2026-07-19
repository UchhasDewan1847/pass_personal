import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'key_store.dart';

/// Enforces "uninstall destroys everything" on iOS.
///
/// iOS deletes the app sandbox on uninstall but keeps Keychain entries. If a
/// user uninstalls and later reinstalls, stale wrapped keys would still be in
/// the Keychain. We keep a marker file in the sandbox (which reliably dies
/// with the app); on launch, no marker + existing Keychain data means this is
/// a fresh install over stale keys — wipe them and the orphaned database.
///
/// On Android both the sandbox and Keystore die on uninstall, so this is a
/// harmless no-op there.
class InstallGuard {
  InstallGuard(this._keyStore);

  final KeyStore _keyStore;

  static const _markerName = '.install_marker';

  Future<void> ensureFreshInstallSafety() async {
    final dir = await getApplicationSupportDirectory();
    final marker = File(p.join(dir.path, _markerName));
    if (await marker.exists()) return;

    await _keyStore.wipeAll();
    final staleDb = File(p.join(dir.path, 'vault.db'));
    if (await staleDb.exists()) {
      await staleDb.delete();
    }
    await marker.create(recursive: true);
  }
}
