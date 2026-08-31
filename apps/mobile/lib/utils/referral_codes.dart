import 'dart:math';

/// Referral helpers: codes look like PIK7K2M9.
class ReferralCodes {
  static const bonusAmount = 2500.0;
  static const userMinWithdrawal = 15000.0;
  static const defaultMinWithdrawal = 5000.0;

  static final _rng = Random.secure();
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  static String normalize(String? raw) {
    return (raw ?? '').trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  }

  static String generate() {
    final buf = StringBuffer('PIK');
    for (var i = 0; i < 6; i++) {
      buf.write(_alphabet[_rng.nextInt(_alphabet.length)]);
    }
    return buf.toString();
  }
}
