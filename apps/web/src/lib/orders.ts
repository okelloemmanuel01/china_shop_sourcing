"use client";

import type { PikUpUser, Shop } from "@pikup/shared";
import { finalPrice, isPackPriced, orderLineTotal, packCount } from "@pikup/shared";
import { API_ROUTES, apiFetch } from "./api";
import type { CartItem } from "./cart";
import { fetchShops } from "./firestore";

export type DeliveryDetails = {
  name: string;
  phone: string;
  address: string;
  city: string;
  notes?: string;
  latitude?: number;
  longitude?: number;
};

export async function findCartShop(shopId: number | null): Promise<Shop | null> {
  if (shopId == null) return null;
  const shops = await fetchShops();
  return shops.find((shop) => shop.id === shopId) ?? null;
}

export async function placeCompatibleOrder(input: {
  profile: PikUpUser;
  items: CartItem[];
  shop: Shop | null;
  delivery: DeliveryDetails;
  paymentMethod: "iotec_pay";
  paymentStatus: "pending" | "paid";
  paymentTransactionId?: string;
  orderTrackingId?: string;
}): Promise<number> {
  if (input.profile.id == null) {
    throw new Error("Your profile is still syncing. Refresh and try again.");
  }
  if (!input.items.length) throw new Error("Your cart is empty.");

  const productTotal = input.items.reduce(
    (sum, item) => sum + orderLineTotal(item.product, item.quantity),
    0,
  );
  const shopId = input.items[0].product.shopId;
  const sellerIds =
    input.shop?.sellerId != null && input.shop.sellerId !== 0
      ? [input.shop.sellerId]
      : [];
  const trackingId = input.orderTrackingId ?? String(Date.now());
  const isPaid = input.paymentStatus === "paid";

  const result = await apiFetch<{ id: number }>(API_ROUTES.orders, {
    method: "POST",
    body: JSON.stringify({
      shop_id: shopId,
      shop_name: input.shop?.name ?? input.items[0].product.shopName ?? "Shop",
      seller_ids: sellerIds,
      total_amount: productTotal,
      product_total: productTotal,
      delivery_address: `${input.delivery.address}, ${input.delivery.city}`,
      delivery_area: input.delivery.city || input.delivery.address,
      delivery_notes: input.delivery.notes?.trim() || undefined,
      delivery_latitude: input.delivery.latitude,
      delivery_longitude: input.delivery.longitude,
      phone: input.delivery.phone,
      customer_name: input.delivery.name,
      payment_method: input.paymentMethod,
      payment_status: input.paymentStatus,
      payment_transaction_id: input.paymentTransactionId,
      order_tracking_id: trackingId,
      order_status: isPaid ? "received" : "awaiting_payment",
      source: "web",
      items: input.items.map((item) => {
        const packItem = isPackPriced(item.product);
        const packs = packCount(item.product, item.quantity);
        return {
          product_id: item.product.id,
          product_name: packItem
            ? `${item.product.name} (${item.quantity} pcs)`
            : item.product.name,
          product_image: item.product.image,
          shop_id: item.product.shopId,
          shop_name: item.product.shopName ?? input.shop?.name ?? "Shop",
          quantity: packItem ? packs : item.quantity,
          price: finalPrice(item.product),
        };
      }),
    }),
  });

  const checkoutPhone = input.delivery.phone.trim();
  if (checkoutPhone) {
    try {
      if (typeof window !== "undefined") {
        window.localStorage.setItem("pikup_checkout_phone", checkoutPhone);
      }
    } catch {
      /* ignore storage errors */
    }
    void apiFetch(API_ROUTES.usersMe, {
      method: "PATCH",
      body: JSON.stringify({ phone: checkoutPhone }),
    }).catch(() => {});
  }

  return result.id;
}
