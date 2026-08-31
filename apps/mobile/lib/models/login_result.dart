enum LoginFailureReason {
  userNotFound,
  wrongPassword,
  invalidEmail,
  weakPassword,
  emailInUse,
  invalidReferralCode,
  unknown,
}

class LoginResult {
  final bool success;
  final LoginFailureReason? reason;
  final String? message;

  const LoginResult._({
    required this.success,
    this.reason,
    this.message,
  });

  const LoginResult.success() : this._(success: true);

  const LoginResult.failure(
    LoginFailureReason reason, {
    String? message,
  }) : this._(success: false, reason: reason, message: message);

  String get displayMessage {
    if (message != null && message!.trim().isNotEmpty) return message!;
    switch (reason) {
      case LoginFailureReason.userNotFound:
        return 'No account exists with this email. Create one to continue.';
      case LoginFailureReason.wrongPassword:
        return 'Incorrect password. Please try again.';
      case LoginFailureReason.invalidEmail:
        return 'Please enter a valid email address.';
      case LoginFailureReason.weakPassword:
        return 'Password must be strong for access. Use at least 10 characters '
            'with an uppercase letter, a number, and a symbol.';
      case LoginFailureReason.emailInUse:
        return 'This email is already registered. Sign in instead.';
      case LoginFailureReason.invalidReferralCode:
        return 'That referral code is invalid. Leave it blank or use a valid code.';
      case LoginFailureReason.unknown:
      case null:
        return 'Unable to continue. Please try again.';
    }
  }
}
