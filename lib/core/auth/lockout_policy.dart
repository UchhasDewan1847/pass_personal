/// Escalating cooldowns after failed unlock attempts. Always active — this is
/// what makes brute-forcing a short PIN impractical without risking the
/// user's data the way wipe-on-failure would.
class LockoutPolicy {
  const LockoutPolicy._();

  static const int freeAttempts = 5;

  /// Cooldown imposed after the Nth consecutive failure.
  static Duration cooldownAfter(int failedAttempts) {
    if (failedAttempts < freeAttempts) return Duration.zero;
    return switch (failedAttempts) {
      5 => const Duration(seconds: 30),
      6 => const Duration(minutes: 1),
      7 => const Duration(minutes: 5),
      8 => const Duration(minutes: 15),
      _ => const Duration(hours: 1),
    };
  }

  /// Time still to wait, given the current failure count, when the last
  /// failure happened, and the current time. Zero means attempts are allowed.
  static Duration remaining({
    required int failedAttempts,
    required DateTime? lastFailureAt,
    required DateTime now,
  }) {
    if (lastFailureAt == null) return Duration.zero;
    final cooldown = cooldownAfter(failedAttempts);
    final elapsed = now.difference(lastFailureAt);
    final left = cooldown - elapsed;
    return left.isNegative ? Duration.zero : left;
  }
}
