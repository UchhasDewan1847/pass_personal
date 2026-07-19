import 'dart:convert';

/// User-tunable security settings plus the persisted lockout counters.
/// Stored as JSON in platform secure storage (see KeyStore).
class AppSettings {
  const AppSettings({
    this.autoLockSeconds = 60,
    this.clipboardClearSeconds = 30,
    this.wipeAfterFailedAttempts,
    this.failedAttempts = 0,
    this.lastFailureAt,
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

  AppSettings copyWith({
    int? autoLockSeconds,
    int? clipboardClearSeconds,
    int? Function()? wipeAfterFailedAttempts,
    int? failedAttempts,
    DateTime? Function()? lastFailureAt,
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
      );

  String toJsonString() => jsonEncode({
        'autoLockSeconds': autoLockSeconds,
        'clipboardClearSeconds': clipboardClearSeconds,
        'wipeAfterFailedAttempts': wipeAfterFailedAttempts,
        'failedAttempts': failedAttempts,
        'lastFailureAt': lastFailureAt?.millisecondsSinceEpoch,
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
    );
  }
}
