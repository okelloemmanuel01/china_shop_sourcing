/// Money rules shared with the web/API.
/// Do not show [adminWalletRate] in any seller or admin UI.
class MoneyRules {
  static const sellerSaleRate = 0.9;
  static const adminWalletRate = 0.08;
  static const maxWithdrawal = 5000000;
  static const feeSummary =
      'UGX 800 (500–60,000), UGX 2,000 (60,001–500,000), UGX 5,000 (500,001–1,000,000), UGX 10,000 (1,000,001–5,000,000)';

  static int withdrawalFee(num amount) {
    final requested = amount.round();
    if (requested <= 0 || requested > maxWithdrawal) return 0;
    if (requested <= 60000) return 800;
    if (requested <= 500000) return 2000;
    if (requested <= 1000000) return 5000;
    return 10000;
  }

  static int withdrawalNet(num amount) {
    final requested = amount.round();
    return requested - withdrawalFee(requested);
  }

  static bool exceedsMax(num amount) => amount.round() > maxWithdrawal;
}
