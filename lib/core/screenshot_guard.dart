import 'package:flutter/services.dart';

/// Toggles OS-level screenshot/screen-recording blocking via a platform
/// channel. Android enforces this for real (FLAG_SECURE); iOS can only hide
/// the app-switcher preview, since iOS has no way to block screenshots.
class ScreenshotGuard {
  static const _channel = MethodChannel('org.agent47.pass_personal/security');

  Future<void> setBlocking(bool enabled) async {
    try {
      await _channel.invokeMethod('setScreenshotBlocking', {
        'enabled': enabled,
      });
    } on PlatformException {
      // Best-effort; native side is secure-by-default regardless.
    }
  }
}
