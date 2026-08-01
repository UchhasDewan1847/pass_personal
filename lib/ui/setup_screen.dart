import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../app/session.dart';
import 'onboarding_screen.dart';

/// First-run: choose a PIN/passphrase, optionally enable fingerprint, and
/// acknowledge that a forgotten PIN means the vault is gone forever.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key, this.afterWipe = false});

  final bool afterWipe;

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final _pinController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _enableBiometric = false;
  bool _biometricAvailable = false;
  bool _acknowledged = false;
  bool _busy = false;
  String? _error;

  /// Once set, we show the onboarding explainer in place of the PIN form,
  /// entirely within this widget's own build() — never via Navigator.push.
  /// This screen is main.dart's `home:` for the whole SessionNeedsSetup
  /// state; if we pushed a route on top of it instead, changing `home:`
  /// later (once session.open() flips state to SessionUnlocked) would
  /// silently update content underneath that pushed route without ever
  /// showing it, leaving the app stuck on the pushed screen forever.
  Uint8List? _pendingDek;

  @override
  void initState() {
    super.initState();
    ref.read(biometricAuthProvider).isAvailable().then((available) {
      if (mounted) {
        setState(() {
          _biometricAvailable = available;
          _enableBiometric = available;
        });
      }
    });
  }

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final pin = _pinController.text;
    if (pin.length < 4) {
      setState(() => _error = 'Use at least 4 characters.');
      return;
    }
    if (pin != _confirmController.text) {
      setState(() => _error = 'The two entries do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final dek = await ref.read(authServiceProvider).setUp(
          pin: pin,
          enableBiometric: _enableBiometric && _biometricAvailable,
        );
    _pinController.clear();
    _confirmController.clear();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pendingDek = dek;
    });
  }

  Future<void> _enterVault() async {
    final dek = _pendingDek;
    if (dek == null || _busy) return;
    setState(() => _busy = true);
    final auth = ref.read(authServiceProvider);
    final settings = await auth.loadSettings();
    await auth.saveSettings(settings.copyWith(onboardingSeen: true));
    ref.invalidate(settingsProvider);
    if (!mounted) return;
    ref.read(sessionProvider.notifier).open(dek);
  }

  @override
  Widget build(BuildContext context) {
    if (_pendingDek != null) {
      return OnboardingScreen(busy: _busy, onContinue: _enterVault);
    }
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset('assets/logo.png', height: 120),
                  const SizedBox(height: 12),
                  Text(
                    widget.afterWipe
                        ? 'Vault destroyed.\nSet up a new one'
                        : 'Set up your vault',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _pinController,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'PIN or passphrase',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmController,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Repeat it',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_biometricAvailable) ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Unlock with fingerprint / face'),
                      value: _enableBiometric,
                      onChanged: (v) => setState(() => _enableBiometric = v),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Card(
                    color: theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Icon(Icons.warning_amber_rounded,
                                  color: theme.colorScheme.onErrorContainer),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'There is NO recovery. If you forget this '
                                  'PIN and lose fingerprint access, your data '
                                  'is permanently unreadable. Nothing is '
                                  'stored outside this device.',
                                  style: TextStyle(
                                    color: theme.colorScheme.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              'I understand',
                              style: TextStyle(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                            value: _acknowledged,
                            onChanged: (v) =>
                                setState(() => _acknowledged = v ?? false),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy || !_acknowledged ? null : _create,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Create vault'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
