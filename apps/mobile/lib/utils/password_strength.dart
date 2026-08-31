/// Shared password strength rules for register/login UX.
class PasswordStrength {
  PasswordStrength._();

  static const String strongRequirementMessage =
      'Password must be strong for access. Use at least 10 characters with an '
      'uppercase letter, a number, and a symbol.';

  static double score(String password) {
    if (password.isEmpty) return 0;
    double s = 0;
    if (password.length >= 6) s += 0.25;
    if (password.length >= 10) s += 0.15;
    if (password.contains(RegExp(r'[A-Z]'))) s += 0.25;
    if (password.contains(RegExp(r'[0-9]'))) s += 0.2;
    if (password.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>_\-]'))) s += 0.15;
    return s.clamp(0.0, 1.0);
  }

  static bool isStrong(String password) => score(password) > 0.75;

  /// Returns an error message when the password is not strong enough.
  static String? validateStrong(String? password) {
    final value = password ?? '';
    if (value.isEmpty) return 'Enter a password';
    if (!isStrong(value)) return strongRequirementMessage;
    return null;
  }

  static String labelFor(double s) {
    if (s <= 0.25) return 'Weak';
    if (s <= 0.5) return 'Fair';
    if (s <= 0.75) return 'Good';
    return 'Strong';
  }
}
