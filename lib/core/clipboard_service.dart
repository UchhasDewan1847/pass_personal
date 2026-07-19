import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Copies secrets to the system clipboard with two protections:
/// - auto-clears after a timeout (only if the clipboard still holds our value);
/// - on Android 13+, marks the clip sensitive via a platform channel so the
///   system keyboard preview masks it and it is excluded from cloud sync.
class SecureClipboard {
  SecureClipboard();

  static const _channel = MethodChannel('org.agent47.pass_personal/clipboard');

  Timer? _clearTimer;
  String? _lastCopied;

  Future<void> copy(String value, {required Duration clearAfter}) async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod('copySensitive', {'text': value});
      } on PlatformException {
        await Clipboard.setData(ClipboardData(text: value));
      }
    } else {
      await Clipboard.setData(ClipboardData(text: value));
    }
    _lastCopied = value;
    _clearTimer?.cancel();
    _clearTimer = Timer(clearAfter, clearIfOurs);
  }

  /// Clears the clipboard, but only if it still contains what we put there —
  /// never stomps on something the user copied elsewhere in the meantime.
  Future<void> clearIfOurs() async {
    _clearTimer?.cancel();
    final ours = _lastCopied;
    if (ours == null) return;
    final current = await Clipboard.getData(Clipboard.kTextPlain);
    if (current?.text == ours) {
      if (Platform.isAndroid) {
        try {
          await _channel.invokeMethod('clear');
        } on PlatformException {
          await Clipboard.setData(const ClipboardData(text: ''));
        }
      } else {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    }
    _lastCopied = null;
  }
}
