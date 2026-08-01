import 'dart:math';

const _lower = 'abcdefghijklmnopqrstuvwxyz';
const _upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _digits = '0123456789';
const _symbols = r'!@#$%^&*()-_=+[]{}';

/// Generates a random password using a CSPRNG, drawing from all four
/// character classes so the result always satisfies a basic strength check.
String generatePassword({int length = 16, bool useSymbols = true}) {
  final random = Random.secure();
  final pool = _lower + _upper + _digits + (useSymbols ? _symbols : '');
  final required = [
    _lower[random.nextInt(_lower.length)],
    _upper[random.nextInt(_upper.length)],
    _digits[random.nextInt(_digits.length)],
    if (useSymbols) _symbols[random.nextInt(_symbols.length)],
  ];
  final chars = [
    ...required,
    for (var i = required.length; i < length; i++) pool[random.nextInt(pool.length)],
  ]..shuffle(random);
  return chars.join();
}

enum PasswordStrength { empty, weak, fair, good, strong }

extension PasswordStrengthDisplay on PasswordStrength {
  String get label => switch (this) {
        PasswordStrength.empty => '',
        PasswordStrength.weak => 'Weak',
        PasswordStrength.fair => 'Fair',
        PasswordStrength.good => 'Good',
        PasswordStrength.strong => 'Strong',
      };

  /// 0..1, for driving a progress bar.
  double get score => switch (this) {
        PasswordStrength.empty => 0,
        PasswordStrength.weak => 0.25,
        PasswordStrength.fair => 0.5,
        PasswordStrength.good => 0.75,
        PasswordStrength.strong => 1,
      };
}

/// A simple heuristic (length + character-class diversity) — not a full
/// entropy/dictionary-attack estimate, just enough to steer users away from
/// short, single-class passwords.
PasswordStrength estimatePasswordStrength(String password) {
  if (password.isEmpty) return PasswordStrength.empty;
  var classes = 0;
  if (password.contains(RegExp(r'[a-z]'))) classes++;
  if (password.contains(RegExp(r'[A-Z]'))) classes++;
  if (password.contains(RegExp(r'[0-9]'))) classes++;
  if (password.contains(RegExp(r'[^a-zA-Z0-9]'))) classes++;

  final length = password.length;
  var points = 0;
  if (length >= 8) points++;
  if (length >= 12) points++;
  if (length >= 16) points++;
  points += classes - 1;

  if (length < 8 || points <= 1) return PasswordStrength.weak;
  if (points == 2) return PasswordStrength.fair;
  if (points == 3) return PasswordStrength.good;
  return PasswordStrength.strong;
}
