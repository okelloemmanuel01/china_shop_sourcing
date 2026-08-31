"use client";

import type { Order, PikUpUser, Shop } from "@pikup/shared";

function norm(value: string | null | undefined): string {
  return (value ?? "").toLowerCase().replace(/[^a-z0-9]/g, "");
}

function namesMatch(a: string | null | undefined, b: string | null | undefined): boolean {
  const left = norm(a);
  const right = norm(b);
  if (!left || !right) return false;
  return left === right || left.includes(right) || right.includes(left);
}

/** Resolve the shop owned by the signed-in seller (mobile SQLite id, email, or name). */
export function findShopForSeller(
  shops: Shop[],
  profile: PikUpUser | null | undefined,
): Shop | undefined {
  if (!profile || !shops.length) return undefined;

  if (profile.id != null) {
    const bySellerId = shops.find((s) => s.sellerId === profile.id);
    if (bySellerId) return bySellerId;
  }

  if (profile.shopName) {
    const byShopName = shops.find((s) => namesMatch(s.name, profile.shopName));
    if (byShopName) return byShopName;
  }

  const email = profile.email?.trim().toLowerCase();
  if (email) {
    const byEmail = shops.find((s) => s.email?.trim().toLowerCase() === email);
    if (byEmail) return byEmail;
  }

  const byName = shops.find((s) => namesMatch(s.name, profile.name));
  if (byName) return byName;

  return undefined;
}

/** Match orders to a seller when local API ids and Firestore seller ids diverge. */
export function orderBelongsToSeller(
  order: Order,
  shop: Shop | undefined,
  profile: PikUpUser | null | undefined,
): boolean {
  if (shop) {
    if (order.shopId != null && order.shopId === shop.id) return true;
    if (order.items?.some((item) => item.shopId === shop.id)) return true;
    if (namesMatch(order.shopName, shop.name)) return true;
    if (order.sellerIds?.includes(shop.sellerId)) return true;
  }

  if (profile?.id != null && order.sellerIds?.includes(profile.id)) return true;
  if (profile && namesMatch(order.shopName, profile.name)) return true;

  return false;
}
