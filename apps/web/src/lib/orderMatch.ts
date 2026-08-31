export function sameUserId(left?: number | null, right?: number | null): boolean {
  if (left == null || right == null) return false;
  const a = Number(left);
  const b = Number(right);
  return Number.isFinite(a) && Number.isFinite(b) && a === b;
}

export function samePhone(left?: string | null, right?: string | null): boolean {
  const a = (left ?? "").replace(/\D/g, "").slice(-9);
  const b = (right ?? "").replace(/\D/g, "").slice(-9);
  return a.length >= 9 && a === b;
}

export function normalizeBuyerId(value?: number | null): number {
  if (value == null) return 0;
  const n = Number(value);
  return Number.isFinite(n) && n > 0 ? n : 0;
}

export function orderBelongsToBuyer(
  order: { userId?: number | null; phone?: string | null },
  filter: { userId?: number | null; phone?: string | null },
): boolean {
  const buyerId = normalizeBuyerId(filter.userId);
  const phone = filter.phone?.trim();
  if (buyerId > 0 && sameUserId(order.userId, buyerId)) return true;
  if (phone && samePhone(order.phone, phone)) return true;
  return false;
}
