import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../app/session.dart';
import '../core/auth/auth_service.dart';

class UnlockScreen extends ConsumerStatefulWidget {
  const UnlockScreen({super.key});

  @override
  ConsumerState<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<UnlockScreen> {
  final _pinController = TextEditingController();
  bool _busy = false;
  bool _biometricEnabled = false;
  String? _error;
  Duration _lockout = Duration.zero;
  Timer? _countdown;

  @override
  void initState() {
    super.initState();
    _refreshLockout();
    ref.read(keyStoreProvider).biometricUnlockEnabled().then((enabled) {
      if (!mounted) return;
      setState(() => _biometricEnabled = enabled);
      // Offer the fingerprint prompt right away — the common unlock path.
      if (enabled) _unlockWithBiometric();
    });
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _refreshLockout() async {
    final remaining = await ref.read(authServiceProvider).lockoutRemaining();
    if (!mounted) return;
    setState(() => _lockout = remaining);
    _startCountdown();
  }

  void _startCountdown() {
    _countdown?.cancel();
    if (_lockout <= Duration.zero) return;
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {
        _lockout -= const Duration(seconds: 1);
        if (_lockout <= Duration.zero) {
          _lockout = Duration.zero;
          _countdown?.cancel();
        }
      });
    });
  }

  Future<void> _unlockWithPin() async {
    final pin = _pinController.text;
    if (pin.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(authServiceProvider).unlockWithPin(pin);
    if (!mounted) return;
    switch (result) {
      case PinUnlocked(:final dek):
        _pinController.clear();
        ref.read(sessionProvider.notifier).open(dek);
      case PinWrong(:final failedAttempts, :final lockout):
        _pinController.clear();
        setState(() {
          _busy = false;
          _error = lockout > Duration.zero
              ? 'Wrong PIN ($failedAttempts failed attempts).'
              : 'Wrong PIN. There is no recovery — check carefully.';
          _lockout = lockout;
        });
        _startCountdown();
      case PinLockedOut(:final remaining):
        setState(() {
          _busy = false;
          _lockout = remaining;
        });
        _startCountdown();
      case PinVaultWiped():
        await ref.read(sessionProvider.notifier).onWiped();
    }
  }

  Future<void> _unlockWithBiometric() async {
    final dek = await ref.read(authServiceProvider).unlockWithBiometric();
    if (dek != null && mounted) {
      ref.read(sessionProvider.notifier).open(dek);
    }
  }

  String _format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) return '${h}h ${m}m ${s}s';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lockedOut = _lockout > Duration.zero;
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
                  Icon(Icons.lock, size: 56, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(
                    'PassPersonal',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 24),
                  if (lockedOut)
                    Card(
                      color: theme.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Too many failed attempts.\n'
                          'Try again in ${_format(_lockout)}.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    )
                  else ...[
                    TextField(
                      controller: _pinController,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => _unlockWithPin(),
                      decoration: const InputDecoration(
                        labelText: 'PIN or passphrase',
                        border: OutlineInputBorder(),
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
                      onPressed: _busy ? null : _unlockWithPin,
                      child: _busy
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Unlock'),
                    ),
                    if (_biometricEnabled) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _unlockWithBiometric,
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Use fingerprint'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
