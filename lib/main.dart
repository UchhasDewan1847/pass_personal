import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/auto_lock.dart';
import 'app/session.dart';
import 'ui/setup_screen.dart';
import 'ui/unlock_screen.dart';
import 'ui/vault_screen.dart';

void main() {
  runApp(const ProviderScope(child: PassPersonalApp()));
}

class PassPersonalApp extends ConsumerWidget {
  const PassPersonalApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return MaterialApp(
      title: 'PassPersonal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00695C)),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00695C),
          brightness: Brightness.dark,
        ),
      ),
      home: switch (session) {
        SessionLoading() =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
        SessionNeedsSetup(:final afterWipe) => SetupScreen(afterWipe: afterWipe),
        SessionLocked() => const UnlockScreen(),
        SessionUnlocked() => const AutoLock(child: VaultScreen()),
      },
    );
  }
}
