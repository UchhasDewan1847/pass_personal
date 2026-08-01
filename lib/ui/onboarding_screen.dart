import 'package:flutter/material.dart';

/// One-time explainer shown right after vault creation, before the first
/// unlock. Covers what the app's automatic protections actually do, so a
/// forgotten PIN or an idle timeout doesn't come as a surprise later.
///
/// Purely presentational: the caller (SetupScreen) owns all state and only
/// swaps this in locally, without ever pushing a Navigator route — see the
/// comment on SetupScreen._pendingDek for why that matters.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({
    super.key,
    required this.busy,
    required this.onContinue,
  });

  final bool busy;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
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
                  Text(
                    'Before you go in',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 24),
                  const _Explainer(
                    icon: Icons.timer_outlined,
                    title: 'Auto-lock',
                    body: 'The vault locks itself after a period of '
                        'inactivity or when the app goes to the background. '
                        'You will need your PIN or biometric again to get '
                        'back in — adjust the timing in Settings.',
                  ),
                  const SizedBox(height: 16),
                  const _Explainer(
                    icon: Icons.fingerprint,
                    title: 'Biometric unlock',
                    body: 'Fingerprint/face unlock is a convenience on top '
                        'of your PIN, not a replacement for it. It never '
                        'leaves this device and cannot be used to recover a '
                        'forgotten PIN.',
                  ),
                  const SizedBox(height: 16),
                  const _Explainer(
                    icon: Icons.copy_outlined,
                    title: 'Clipboard auto-clear',
                    body: 'Copied passwords and other sensitive values are '
                        'wiped from the clipboard automatically a short '
                        'while after copying, so they do not linger for '
                        'other apps to read.',
                  ),
                  const SizedBox(height: 32),
                  FilledButton(
                    onPressed: busy ? null : onContinue,
                    child: busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Got it, enter my vault'),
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

class _Explainer extends StatelessWidget {
  const _Explainer({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: theme.colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(body, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}
