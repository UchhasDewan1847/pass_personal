import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';
import 'session.dart';

/// Locks the vault automatically:
/// - immediately-on-return if the app spent longer than the configured
///   timeout in the background;
/// - after the same timeout of no touch input while in the foreground.
class AutoLock extends ConsumerStatefulWidget {
  const AutoLock({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AutoLock> createState() => _AutoLockState();
}

class _AutoLockState extends ConsumerState<AutoLock>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restartIdleTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idleTimer?.cancel();
    super.dispose();
  }

  Future<int> _timeoutSeconds() async =>
      (await ref.read(settingsProvider.future)).autoLockSeconds;

  Future<void> _lock() async {
    // Never leave a secret on the clipboard past a lock.
    await ref.read(secureClipboardProvider).clearIfOurs();
    await ref.read(sessionProvider.notifier).lock();
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    _timeoutSeconds().then((seconds) {
      if (!mounted || seconds <= 0) return;
      _idleTimer = Timer(Duration(seconds: seconds), () {
        if (ref.read(sessionProvider) is SessionUnlocked) _lock();
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (ref.read(sessionProvider) is! SessionUnlocked) return;
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _backgroundedAt ??= DateTime.now();
      case AppLifecycleState.resumed:
        final since = _backgroundedAt;
        _backgroundedAt = null;
        if (since != null) {
          final away = DateTime.now().difference(since).inSeconds;
          if (away >= await _timeoutSeconds()) {
            await _lock();
            return;
          }
        }
        _restartIdleTimer();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Any touch anywhere resets the idle countdown.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _restartIdleTimer(),
      child: widget.child,
    );
  }
}
