import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/auth/auth_service.dart';

/// Fresh identity check for sensitive in-session actions (revealing a field,
/// exporting the vault). Prefers the fingerprint prompt; falls back to
/// re-entering the PIN when biometrics aren't enrolled. The PIN path runs
/// through the normal unlock (and therefore the lockout counters).
Future<bool> reauthenticate(
  BuildContext context,
  WidgetRef ref, {
  required String reason,
}) async {
  final keyStore = ref.read(keyStoreProvider);
  final auth = ref.read(authServiceProvider);

  if (await keyStore.biometricUnlockEnabled()) {
    return auth.confirmBiometric(reason);
  }
  if (!context.mounted) return false;
  return await showDialog<bool>(
        context: context,
        builder: (context) => _PinReauthDialog(reason: reason),
      ) ??
      false;
}

class _PinReauthDialog extends ConsumerStatefulWidget {
  const _PinReauthDialog({required this.reason});
  final String reason;

  @override
  ConsumerState<_PinReauthDialog> createState() => _PinReauthDialogState();
}

class _PinReauthDialogState extends ConsumerState<_PinReauthDialog> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result =
        await ref.read(authServiceProvider).unlockWithPin(_controller.text);
    if (!mounted) return;
    if (result is PinUnlocked) {
      // Only confirming presence — discard the key material immediately.
      result.dek.fillRange(0, result.dek.length, 0);
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = result is PinLockedOut
          ? 'Locked out. Try again later.'
          : 'Wrong PIN.';
    });
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Confirm it\'s you'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.reason),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            obscureText: true,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _verify(),
            decoration: InputDecoration(
              labelText: 'PIN or passphrase',
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _verify,
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}
