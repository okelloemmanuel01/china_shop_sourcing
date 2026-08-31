import { isLocalSqlite, query } from "../db/pool.js";
import { notifyDeliveryFeePaid } from "./fcm.js";
import { ADMIN_WALLET_RATE, SELLER_SALE_RATE } from "./money.js";
import { listAdminIds } from "./notifications.js";

export const DELIVERY_TRACKING_SUFFIX = "-delivery";

export function isDeliveryTrackingId(trackingId: string): boolean {
  return trackingId.endsWith(DELIVERY_TRACKING_SUFFIX);
}

export function deliveryTrackingIdForOrder(orderId: string | number): string {
  return `${orderId}${DELIVERY_TRACKING_SUFFIX}`;
}

function normName(value: unknown): string {
  return String(value ?? "")
    .toLowerCase()
    .replace(/[^a-z0-9]/g, "");
}

async function ensureWallet(userId: number) {
  await query(
    `INSERT INTO wallets (user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING`,
    [userId],
  );
}

async function creditWallet(input: {
  userId: number;
  orderId: number;
  amount: number;
  type: "product_sale" | "delivery_fee" | "admin_commission";
  reference: string;
}) {
  if (input.amount <= 0) return;
  await ensureWallet(input.userId);
  const existing = await query(
    `SELECT id FROM wallet_transactions WHERE user_id = $1 AND order_id = $2 AND type = $3`,
    [input.userId, input.orderId, input.type],
  );
  if (existing.rows[0]) return;

  await query(
    `INSERT INTO wallet_transactions (user_id, order_id, type, amount, status, reference)
     VALUES ($1, $2, $3, $4, 'completed', $5)`,
    [input.userId, input.orderId, input.type, input.amount, input.reference],
  );
  await query(
    `UPDATE wallets SET balance = balance + $1, total_earned = total_earned + $1, updated_at = NOW()
     WHERE user_id = $2`,
    [input.amount, input.userId],
  );
}

async function userExists(userId: number): Promise<boolean> {
  const result = await query(`SELECT id FROM users WHERE id = $1`, [userId]);
  return Boolean(result.rows[0]);
}

/** Prefer payout_user_id (set when seller quotes), then known local user ids, then shop. */
export async function resolveSellerId(
  order: Record<string, unknown>,
): Promise<number | null> {
  const payout = Number(order.payout_user_id);
  if (payout > 0 && (await userExists(payout))) return payout;

  const sellerIds = Array.isArray(order.seller_ids)
    ? (order.seller_ids as unknown[]).map((id) => Number(id)).filter((id) => id > 0)
    : [];
  for (const id of sellerIds) {
    if (await userExists(id)) return id;
  }

  const shopId = Number(order.shop_id);
  if (shopId) {
    const shop = await query(`SELECT seller_id FROM shops WHERE id = $1`, [shopId]);
    const sellerId = Number(shop.rows[0]?.seller_id);
    if (sellerId > 0 && (await userExists(sellerId))) return sellerId;
  }

  if (isLocalSqlite()) {
    const sellers = await query<{ id: number; name: string; email: string }>(
      `SELECT id, name, email, role FROM users WHERE role = $1`,
      ["seller"],
    );
    const shopKey = normName(order.shop_name);
    for (const row of sellers.rows) {
      const nameKey = normName(row.name);
      const emailKey = normName(String(row.email).split("@")[0]);
      if (
        shopKey &&
        (shopKey.includes(nameKey) ||
          nameKey.includes(shopKey) ||
          shopKey.includes(emailKey) ||
          emailKey.includes(shopKey))
      ) {
        return Number(row.id);
      }
    }
    if (sellers.rows.length === 1) return Number(sellers.rows[0].id);
  }

  // Never credit an id that is not a real local/API user (e.g. mobile SQLite seller id).
  return null;
}

/** Mark product payment paid / order received — wallet credit waits for delivery confirm. */
export async function settleProductPayment(orderId: number, transactionId?: string) {
  const result = await query(`SELECT * FROM orders WHERE id = $1`, [orderId]);
  const order = result.rows[0];
  if (!order) return;

  // Keep existing post-checkout status if already past received (e.g. delivery_quoted).
  const current = String(order.order_status ?? "");
  const nextStatus =
    current === "awaiting_payment" || current === "pending" || !current
      ? "received"
      : current;

  await query(
    `UPDATE orders SET
       payment_status = 'paid',
       order_status = $2,
       payment_transaction_id = COALESCE($3, payment_transaction_id),
       updated_at = NOW()
     WHERE id = $1`,
    [orderId, nextStatus, transactionId ?? null],
  );
}

export async function settleDeliveryPayment(orderId: number, transactionId?: string) {
  const result = await query(`SELECT * FROM orders WHERE id = $1`, [orderId]);
  const order = result.rows[0];
  if (!order) return;

  await query(
    `UPDATE orders SET
       delivery_fee_status = 'paid',
       order_status = 'delivery_paid',
       updated_at = NOW()
     WHERE id = $1`,
    [orderId],
  );

  if (order.delivery_fee_settled_at) return;

  const sellerId = await resolveSellerId(order);
  if (!sellerId) {
    console.warn("No seller id for delivery fee credit", orderId);
    return;
  }

  // Seller receives 100% of the quoted delivery fee.
  const amount = Number(order.delivery_fee_amount) || 0;
  await creditWallet({
    userId: sellerId,
    orderId,
    amount,
    type: "delivery_fee",
    reference: transactionId ?? `delivery-${orderId}`,
  });

  await query(
    `UPDATE orders SET delivery_fee_settled_at = NOW(), updated_at = NOW() WHERE id = $1`,
    [orderId],
  );

  void notifyDeliveryFeePaid({
    orderId,
    sellerId,
    amount,
  }).catch((err) => console.warn("FCM delivery fee paid failed:", err));
}

/** After buyer confirms delivery — credit product sale to the seller wallet. */
export async function creditSellerOnDeliveryConfirm(orderId: number | string) {
  const result = await query(`SELECT * FROM orders WHERE id = $1`, [orderId]);
  const order = result.rows[0];
  if (!order) return;

  if (order.seller_settled_at) return;

  const sellerId = await resolveSellerId(order);
  if (!sellerId) {
    console.warn("No seller id for order wallet credit", orderId);
    return;
  }

  const amount =
    Number(order.seller_amount) ||
    Math.round(Number(order.product_total || 0) * SELLER_SALE_RATE);
  await creditWallet({
    userId: sellerId,
    orderId: Number(order.id),
    amount,
    type: "product_sale",
    reference: `sale-${orderId}`,
  });

  const commission = Math.round(Number(order.product_total || 0) * ADMIN_WALLET_RATE);
  const adminId = (await listAdminIds())[0];
  if (adminId && commission > 0) {
    await creditWallet({
      userId: adminId,
      orderId: Number(order.id),
      amount: commission,
      type: "admin_commission",
      reference: `commission-${orderId}`,
    });
  }

  await query(
    `UPDATE orders SET seller_settled_at = NOW(), updated_at = NOW() WHERE id = $1`,
    [orderId],
  );
}

export async function handlePaymentSuccess(trackingId: string, transactionId?: string) {
  const isDelivery = isDeliveryTrackingId(trackingId);
  const orderIdStr = isDelivery
    ? trackingId.slice(0, -DELIVERY_TRACKING_SUFFIX.length)
    : trackingId;

  const byTracking = await query(
    `SELECT id FROM orders WHERE order_tracking_id = $1 OR delivery_tracking_id = $1 OR id::text = $2`,
    [trackingId, orderIdStr],
  );
  const orderId = Number(byTracking.rows[0]?.id ?? orderIdStr);
  if (!Number.isFinite(orderId)) return;

  if (isDelivery) {
    await settleDeliveryPayment(orderId, transactionId);
  } else {
    await settleProductPayment(orderId, transactionId);
  }
}
