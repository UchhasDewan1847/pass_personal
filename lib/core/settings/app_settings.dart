import 'dart:convert';

import 'package:flutter/material.dart';

/// User-tunable security settings plus the persisted lockout counters.
/// Stored as JSON in platform secure storage (see KeyStore).
class AppSettings {
  const AppSettings({
    this.autoLockSeconds = 60,
    this.clipboardClearSeconds = 30,
    this.wipeAfterFailedAttempts,
    this.failedAttempts = 0,
    this.lastFailureAt,
    this.themeMode = ThemeMode.system,
    this.onboardingSeen = false,
    this.blockScreenshots = true,
  });

  /// Lock the vault after this long in the background or idle.
  final int autoLockSeconds;

  /// Clear copied secrets from the clipboard after this long.
  final int clipboardClearSeconds;

  /// Opt-in: destroy the vault after this many consecutive failed unlocks.
  /// Null (the default) means never auto-wipe; escalating lockout still applies.
  final int? wipeAfterFailedAttempts;

  final int failedAttempts;
  final DateTime? lastFailureAt;

  /// Light/dark/system appearance preference.
  final ThemeMode themeMode;

  /// Whether the first-run security explainer has already been shown.
  final bool onboardingSeen;

  /// Blocks screenshots and hides app contents from the recent-apps preview.
  /// Android: enforced via FLAG_SECURE (screenshots literally fail).
  /// iOS: can only hide the app-switcher preview — screenshots can't be
  /// blocked on iOS.
  final bool blockScreenshots;

  AppSettings copyWith({
    int? autoLockSeconds,
    int? clipboardClearSeconds,
    int? Function()? wipeAfterFailedAttempts,
    int? failedAttempts,
    DateTime? Function()? lastFailureAt,
    ThemeMode? themeMode,
    bool? onboardingSeen,
    bool? blockScreenshots,
  }) =>
      AppSettings(
        autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
        clipboardClearSeconds:
            clipboardClearSeconds ?? this.clipboardClearSeconds,
        wipeAfterFailedAttempts: wipeAfterFailedAttempts != null
            ? wipeAfterFailedAttempts()
            : this.wipeAfterFailedAttempts,
        failedAttempts: failedAttempts ?? this.failedAttempts,
        lastFailureAt:
            lastFailureAt != null ? lastFailureAt() : this.lastFailureAt,
        themeMode: themeMode ?? this.themeMode,
        onboardingSeen: onboardingSeen ?? this.onboardingSeen,
        blockScreenshots: blockScreenshots ?? this.blockScreenshots,
      );

  String toJsonString() => jsonEncode({
        'autoLockSeconds': autoLockSeconds,
        'clipboardClearSeconds': clipboardClearSeconds,
        'wipeAfterFailedAttempts': wipeAfterFailedAttempts,
        'failedAttempts': failedAttempts,
        'lastFailureAt': lastFailureAt?.millisecondsSinceEpoch,
        'themeMode': themeMode.name,
        'onboardingSeen': onboardingSeen,
        'blockScreenshots': blockScreenshots,
      });

  factory AppSettings.fromJsonString(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final lastFailure = json['lastFailureAt'] as int?;
    return AppSettings(
      autoLockSeconds: json['autoLockSeconds'] as int? ?? 60,
      clipboardClearSeconds: json['clipboardClearSeconds'] as int? ?? 30,
      wipeAfterFailedAttempts: json['wipeAfterFailedAttempts'] as int?,
      failedAttempts: json['failedAttempts'] as int? ?? 0,
      lastFailureAt: lastFailure == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastFailure),
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == json['themeMode'],
        orElse: () => ThemeMode.system,
      ),
      onboardingSeen: json['onboardingSeen'] as bool? ?? false,
      blockScreenshots: json['blockScreenshots'] as bool? ?? true,
    );
  }
}
