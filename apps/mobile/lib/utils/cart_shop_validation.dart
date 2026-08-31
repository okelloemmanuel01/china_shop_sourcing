class SingleShopValidation {
  final bool isValid;
  final int? shopId;
  final String? shopName;
  final List<String> shopNames;

  const SingleShopValidation({
    required this.isValid,
    this.shopId,
    this.shopName,
    this.shopNames = const [],
  });
}
