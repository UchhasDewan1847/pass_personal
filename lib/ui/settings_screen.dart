import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../app/session.dart';
import '../core/auth/auth_service.dart';
import '../core/settings/app_settings.dart';
import 'reauth.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _biometricEnabled = false;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    ref.read(keyStoreProvider).biometricUnlockEnabled().then((enabled) {
      if (mounted) setState(() => _biometricEnabled = enabled);
    });
    ref.read(biometricAuthProvider).isAvailable().then((available) {
      if (mounted) setState(() => _biometricAvailable = available);
    });
  }

  Future<void> _update(AppSettings Function(AppSettings) change) async {
    final auth = ref.read(authServiceProvider);
    await auth.saveSettings(change(await auth.loadSettings()));
    ref.invalidate(settingsProvider);
  }

  Future<void> _toggleBiometric(bool enable) async {
    final keyStore = ref.read(keyStoreProvider);
    if (!enable) {
      await keyStore.disableBiometricUnlock();
      setState(() => _biometricEnabled = false);
      return;
    }
    final session = ref.read(sessionProvider);
    if (session is! SessionUnlocked) return;
    final ok = await ref
        .read(biometricAuthProvider)
        .authenticate('Enable fingerprint unlock');
    if (!ok) return;
    await keyStore.saveBiometricDek(session.dek);
    if (mounted) setState(() => _biometricEnabled = true);
  }

  Future<void> _changePin() async {
    final result = await showDialog<PinUnlockResult>(
      context: context,
      builder: (_) => const _ChangePinDialog(),
    );
    if (!mounted || result == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result is PinUnlocked ? 'PIN changed.' : 'PIN change failed.',
        ),
      ),
    );
  }

  Future<void> _setWipePolicy(int? attempts) async {
    if (attempts != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Enable auto-destruction?'),
          content: Text(
            'After $attempts consecutive failed unlock attempts the entire '
            'vault will be destroyed permanently. Anyone playing with your '
            'phone could trigger this. Are you sure?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Enable'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await _update(
      (s) => s.copyWith(wipeAfterFailedAttempts: () => attempts),
    );
    if (mounted) setState(() {});
  }

  Future<void> _destroyVault() async {
    final authorized = await reauthenticate(
      context,
      ref,
      reason: 'Destroy the entire vault',
    );
    if (!authorized || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Destroy everything?'),
        content: const Text(
          'All entries and keys will be erased permanently. '
          'There is no undo and no recovery.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Destroy'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(authServiceProvider).wipeEverything();
    await ref.read(sessionProvider.notifier).onWiped();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Failed to load settings: $e')),
        data: (settings) => ListView(
          children: [
            const _SectionHeader('Appearance'),
            ListTile(
              title: const Text('Theme'),
              trailing: DropdownButton<ThemeMode>(
                value: settings.themeMode,
                items: const [
                  DropdownMenuItem(
                    value: ThemeMode.system,
                    child: Text('System'),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.light,
                    child: Text('Light'),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.dark,
                    child: Text('Dark'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) _update((s) => s.copyWith(themeMode: v));
                },
              ),
            ),
            const Divider(),
            const _SectionHeader('Privacy'),
            SwitchListTile(
              title: const Text('Block screenshots'),
              subtitle: Text(
                Platform.isIOS
                    ? 'Hides the app preview in the app switcher. iOS has '
                        'no way to block screenshots outright.'
                    : 'Prevents screenshots, screen recording, and hides '
                        'the app preview in the recent-apps list.',
              ),
              value: settings.blockScreenshots,
              onChanged: (v) => _update((s) => s.copyWith(blockScreenshots: v)),
            ),
            const Divider(),
            const _SectionHeader('Unlocking'),
            SwitchListTile(
              title: const Text('Fingerprint / face unlock'),
              subtitle: _biometricAvailable
                  ? null
                  : const Text('No biometrics enrolled on this device'),
              value: _biometricEnabled,
              onChanged: _biometricAvailable ? _toggleBiometric : null,
            ),
            ListTile(
              title: const Text('Change PIN / passphrase'),
              leading: const Icon(Icons.password),
              onTap: _changePin,
            ),
            const Divider(),
            const _SectionHeader('Automatic locking'),
            ListTile(
              title: const Text('Auto-lock after'),
              trailing: DropdownButton<int>(
                value: settings.autoLockSeconds,
                items: const [
                  DropdownMenuItem(value: 30, child: Text('30 seconds')),
                  DropdownMenuItem(value: 60, child: Text('1 minute')),
                  DropdownMenuItem(value: 300, child: Text('5 minutes')),
                  DropdownMenuItem(value: 900, child: Text('15 minutes')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    _update((s) => s.copyWith(autoLockSeconds: v));
                  }
                },
              ),
            ),
            ListTile(
              title: const Text('Clear clipboard after'),
              trailing: DropdownButton<int>(
                value: settings.clipboardClearSeconds,
                items: const [
                  DropdownMenuItem(value: 15, child: Text('15 seconds')),
                  DropdownMenuItem(value: 30, child: Text('30 seconds')),
                  DropdownMenuItem(value: 60, child: Text('1 minute')),
                  DropdownMenuItem(value: 120, child: Text('2 minutes')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    _update((s) => s.copyWith(clipboardClearSeconds: v));
                  }
                },
              ),
            ),
            const Divider(),
            const _SectionHeader('Danger zone'),
            ListTile(
              title: const Text('Destroy vault after failed attempts'),
              subtitle: const Text(
                'Escalating lockout always applies. This additionally wipes '
                'everything after too many wrong PINs.',
              ),
              trailing: DropdownButton<int?>(
                value: settings.wipeAfterFailedAttempts,
                items: const [
                  DropdownMenuItem(value: null, child: Text('Off')),
                  DropdownMenuItem(value: 5, child: Text('5')),
                  DropdownMenuItem(value: 10, child: Text('10')),
                  DropdownMenuItem(value: 20, child: Text('20')),
                ],
                onChanged: _setWipePolicy,
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_forever,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Destroy vault now',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              subtitle: const Text('Erase every entry and key. No recovery.'),
              onTap: _destroyVault,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
        ),
      );
}

class _ChangePinDialog extends ConsumerStatefulWidget {
  const _ChangePinDialog();

  @override
  ConsumerState<_ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends ConsumerState<_ChangePinDialog> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_new.text.length < 4) {
      setState(() => _error = 'Use at least 4 characters.');
      return;
    }
    if (_new.text != _confirm.text) {
      setState(() => _error = 'New entries do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authServiceProvider)
        .changePin(oldPin: _old.text, newPin: _new.text);
    if (!mounted) return;
    if (result is PinUnlocked) {
      Navigator.of(context).pop(result);
      return;
    }
    setState(() {
      _busy = false;
      _error = result is PinLockedOut
          ? 'Locked out. Try again later.'
          : 'Current PIN is wrong.';
    });
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        );
    return AlertDialog(
      title: const Text('Change PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _old,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: deco('Current PIN'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _new,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: deco('New PIN'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _confirm,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: deco('Repeat new PIN'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('Change'),
        ),
      ],
    );
  }
}
