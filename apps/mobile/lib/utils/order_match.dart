import '../models/order.dart';

bool samePhone(String? left, String? right) {
  final a = (left ?? '').replaceAll(RegExp(r'\D'), '');
  final b = (right ?? '').replaceAll(RegExp(r'\D'), '');
  final aTail = a.length >= 9 ? a.substring(a.length - 9) : a;
  final bTail = b.length >= 9 ? b.substring(b.length - 9) : b;
  return aTail.length >= 9 && aTail == bTail;
}

bool orderBelongsToBuyer(
  {required int? orderUserId,
  required String? orderPhone,
  required int? buyerUserId,
  required String? buyerPhone}) {
  if (buyerUserId != null &&
      buyerUserId > 0 &&
      orderUserId != null &&
      orderUserId == buyerUserId) {
    return true;
  }
  if (buyerPhone != null &&
      buyerPhone.isNotEmpty &&
      samePhone(orderPhone, buyerPhone)) {
    return true;
  }
  return false;
}

String _normName(String? value) {
  return (value ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

bool namesMatch(String? left, String? right) {
  final a = _normName(left);
  final b = _normName(right);
  if (a.isEmpty || b.isEmpty) return false;
  return a == b || a.contains(b) || b.contains(a);
}

/// Match seller orders when API ids and Firestore seller ids diverge (web parity).
bool orderBelongsToSeller(
  Order order, {
  int? shopId,
  String? shopName,
  int? sellerId,
  int? shopSellerId,
  String? sellerName,
}) {
  if (shopId != null) {
    if (order.shopId == shopId) return true;
    for (final item in order.items) {
      if (item is! Map) continue;
      final raw = item['shop_id'] ?? item['shopId'];
      final parsed = raw is int ? raw : int.tryParse('$raw');
      if (parsed == shopId) return true;
    }
  }

  if (shopName != null && namesMatch(order.shopName, shopName)) return true;
  if (sellerId != null && order.sellerIds.contains(sellerId)) return true;
  if (shopSellerId != null && order.sellerIds.contains(shopSellerId)) return true;
  if (sellerName != null && namesMatch(order.shopName, sellerName)) return true;

  return false;
}
