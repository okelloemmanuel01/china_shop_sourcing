import { admin, initFirebaseAdmin } from "../firebase-admin.js";
import { query } from "../db/pool.js";
import {
  listAdminIds,
  recordInbox,
  type InboxRole,
} from "./notifications.js";

type NotifyInput = {
  title: string;
  body: string;
  channelId: string;
  data?: Record<string, string>;
  priority?: "high" | "normal";
};

function ensureAdmin() {
  try {
    initFirebaseAdmin();
    return true;
  } catch (err) {
    console.warn("FCM: Firebase Admin init failed:", err);
    return false;
  }
}

/** Collect FCM tokens for a numeric user id (API DB + Firestore users). */
export async function resolveFcmTokens(userId: number): Promise<string[]> {
  const tokens = new Set<string>();
  if (!userId || userId <= 0) return [];

  try {
    const rows = await query<{ fcm_token: string | null; firebase_uid: string | null }>(
      `SELECT fcm_token, firebase_uid FROM users WHERE id = $1`,
      [userId],
    );
    const row = rows.rows[0];
    if (row?.fcm_token) tokens.add(String(row.fcm_token));

    if (ensureAdmin()) {
      const db = admin.firestore();
      if (row?.firebase_uid) {
        const doc = await db.collection("users").doc(String(row.firebase_uid)).get();
        const t = doc.data()?.fcm_token;
        if (typeof t === "string" && t) tokens.add(t);
      }
      const snap = await db
        .collection("users")
        .where("id", "==", userId)
        .limit(3)
        .get();
      for (const doc of snap.docs) {
        const t = doc.data()?.fcm_token;
        if (typeof t === "string" && t) tokens.add(t);
      }
    }
  } catch (err) {
    console.warn(`FCM token lookup failed for user ${userId}:`, err);
  }

  return [...tokens];
}

async function queueFcmDoc(input: {
  type: "token" | "topic";
  token?: string;
  topic?: string;
  title: string;
  body: string;
  channelId: string;
  data: Record<string, string>;
  priority: "high" | "normal";
}) {
  if (!ensureAdmin()) return;
  try {
    await admin.firestore().collection("fcm_queue").add({
      type: input.type,
      ...(input.token ? { token: input.token } : {}),
      ...(input.topic ? { topic: input.topic } : {}),
      title: input.title,
      body: input.body,
      data: input.data,
      channel_id: input.channelId,
      priority: input.priority,
      created_at: admin.firestore.FieldValue.serverTimestamp(),
      status: "pending",
      source: "api",
    });
  } catch (err) {
    console.warn("FCM queue write failed:", err);
  }
}

async function sendToToken(
  token: string,
  input: NotifyInput,
): Promise<boolean> {
  if (!ensureAdmin()) {
    await queueFcmDoc({
      type: "token",
      token,
      title: input.title,
      body: input.body,
      channelId: input.channelId,
      data: input.data ?? {},
      priority: input.priority ?? "high",
    });
    return false;
  }

  const priority = input.priority ?? "high";
  const data = Object.fromEntries(
    Object.entries(input.data ?? {}).map(([k, v]) => [k, String(v)]),
  );

  try {
    await admin.messaging().send({
      token,
      notification: { title: input.title, body: input.body },
      data,
      android: {
        priority: priority === "normal" ? "normal" : "high",
        notification: {
          channelId: input.channelId,
          sound: "default",
          priority: priority === "high" ? "high" : "default",
        },
      },
      apns: {
        headers: { "apns-priority": priority === "high" ? "10" : "5" },
        payload: {
          aps: { sound: "default", badge: 1, contentAvailable: true },
        },
      },
    });
    return true;
  } catch (err) {
    console.warn("FCM direct send failed, queueing:", err);
    await queueFcmDoc({
      type: "token",
      token,
      title: input.title,
      body: input.body,
      channelId: input.channelId,
      data,
      priority,
    });
    return false;
  }
}

async function sendToTopic(topic: string, input: NotifyInput): Promise<void> {
  const priority = input.priority ?? "high";
  const data = Object.fromEntries(
    Object.entries(input.data ?? {}).map(([k, v]) => [k, String(v)]),
  );
  if (!ensureAdmin()) {
    await queueFcmDoc({
      type: "topic",
      topic,
      title: input.title,
      body: input.body,
      channelId: input.channelId,
      data,
      priority,
    });
    return;
  }
  try {
    await admin.messaging().send({
      topic,
      notification: { title: input.title, body: input.body },
      data,
      android: {
        priority: priority === "normal" ? "normal" : "high",
        notification: {
          channelId: input.channelId,
          sound: "default",
          priority: priority === "high" ? "high" : "default",
        },
      },
    });
  } catch (err) {
    console.warn("FCM topic send failed, queueing:", err);
    await queueFcmDoc({
      type: "topic",
      topic,
      title: input.title,
      body: input.body,
      channelId: input.channelId,
      data,
      priority,
    });
  }
}

async function pushAndInbox(
  userIds: Array<number | null | undefined>,
  role: InboxRole,
  input: NotifyInput & {
    type: string;
    orderId?: string | number;
    shopName?: string;
  },
): Promise<void> {
  const unique = [
    ...new Set(
      userIds
        .map((id) => Number(id))
        .filter((id) => Number.isFinite(id) && id > 0),
    ),
  ];
  if (unique.length) {
    await recordInbox(
      unique.map((userId) => ({
        userId,
        role,
        title: input.title,
        body: input.body,
        type: input.type,
        orderId: input.orderId,
        shopName: input.shopName,
      })),
    );
  }
  await notifyUserIds(unique, input);
}

export async function notifyUserIds(
  userIds: Array<number | null | undefined>,
  input: NotifyInput,
): Promise<void> {
  const unique = [
    ...new Set(
      userIds
        .map((id) => Number(id))
        .filter((id) => Number.isFinite(id) && id > 0),
    ),
  ];
  await Promise.all(
    unique.map(async (userId) => {
      const tokens = await resolveFcmTokens(userId);
      if (!tokens.length) {
        console.warn(`FCM: no token for user ${userId}`);
        return;
      }
      await Promise.all(tokens.map((token) => sendToToken(token, input)));
    }),
  );
}

function baseData(
  type: string,
  orderId?: string | number,
  extra: Record<string, string> = {},
): Record<string, string> {
  return {
    type,
    click_action: "FLUTTER_NOTIFICATION_CLICK",
    ...(orderId != null ? { order_id: String(orderId) } : {}),
    ...extra,
  };
}

export async function notifyNewOrder(input: {
  orderId: string | number;
  customerId: number;
  customerName: string;
  amount: number;
  sellerIds: number[];
  shopName?: string;
}) {
  const amountLabel = `UGX ${Math.round(input.amount).toLocaleString()}`;
  const shop = input.shopName?.trim() || "a shop";
  await pushAndInbox(input.sellerIds, "seller", {
    title: `🛍️ New Order #${input.orderId}`,
    body: `From ${input.customerName} — ${amountLabel}`,
    channelId: "seller_channel",
    type: "new_order",
    orderId: input.orderId,
    shopName: input.shopName,
    data: baseData("new_order", input.orderId, {
      shop_name: shop,
    }),
  });
  await pushAndInbox([input.customerId], "user", {
    title: "🎉 Order Placed Successfully!",
    body: `Your order #${input.orderId} has been placed. We'll notify you when the seller confirms it.`,
    channelId: "orders_channel",
    type: "order_placed",
    orderId: input.orderId,
    shopName: input.shopName,
    data: baseData("order_placed", input.orderId),
  });

  const adminTitle = `📦 ${shop} received an order`;
  const adminBody = `Order #${input.orderId} from ${input.customerName} — ${amountLabel}`;
  const adminInput: NotifyInput & {
    type: string;
    orderId: string | number;
    shopName?: string;
  } = {
    title: adminTitle,
    body: adminBody,
    channelId: "orders_channel",
    type: "shop_order_received",
    orderId: input.orderId,
    shopName: input.shopName,
    data: baseData("shop_order_received", input.orderId, {
      shop_name: shop,
    }),
  };
  const adminIds = await listAdminIds();
  await pushAndInbox(adminIds, "admin", adminInput);
  await sendToTopic("admins", adminInput);
}

export async function notifyDeliveryFeeQuoted(input: {
  orderId: string | number;
  customerId: number;
  sellerId?: number;
  amount: number;
}) {
  await pushAndInbox([input.customerId], "user", {
    title: input.amount > 0 ? "📦 Delivery fee quoted" : "🎁 Free delivery",
    body:
      input.amount > 0
        ? `Order #${input.orderId} — pay UGX ${Math.round(input.amount).toLocaleString()} delivery fee to proceed.`
        : `Order #${input.orderId} — the seller set delivery as free. No payment needed.`,
    channelId: "orders_channel",
    type: "delivery_fee_quoted",
    orderId: input.orderId,
    data: baseData("delivery_fee_quoted", input.orderId),
  });
  if (input.sellerId) {
    await pushAndInbox([input.sellerId], "seller", {
      title: input.amount > 0 ? "📦 Delivery quote sent" : "🎁 Free delivery set",
      body:
        input.amount > 0
          ? `Order #${input.orderId} — buyer was asked to pay UGX ${Math.round(input.amount).toLocaleString()} delivery.`
          : `Order #${input.orderId} — delivery is free. Confirm the order to send it out.`,
      channelId: "seller_channel",
      type: "delivery_quote_set",
      orderId: input.orderId,
      data: baseData("delivery_quote_set", input.orderId),
    });
  }
}

export async function notifyDeliveryFeePaid(input: {
  orderId: string | number;
  sellerId: number;
  amount: number;
}) {
  await pushAndInbox([input.sellerId], "seller", {
    title: "💰 Delivery fee paid",
    body: `Order #${input.orderId} — UGX ${Math.round(input.amount).toLocaleString()} delivery fee received.`,
    channelId: "seller_channel",
    type: "delivery_fee_paid",
    orderId: input.orderId,
    data: baseData("delivery_fee_paid", input.orderId),
  });
  await pushAndInbox([input.sellerId], "seller", {
    title: "💰 Delivery fee credited",
    body: `UGX ${Math.round(input.amount).toLocaleString()} added to your wallet (delivery-${input.orderId}).`,
    channelId: "seller_channel",
    type: "wallet_credit",
    orderId: input.orderId,
    data: baseData("wallet_credit", input.orderId),
  });
}

export async function notifyOrderDispatched(input: {
  orderId: string | number;
  customerId: number;
  courierName?: string | null;
  courierPhone?: string | null;
}) {
  const courier = input.courierName?.trim() || "your courier";
  const phone = input.courierPhone?.trim();
  await pushAndInbox([input.customerId], "user", {
    title: "🚚 Order on the way",
    body: phone
      ? `Order #${input.orderId} is with ${courier} (${phone}).`
      : `Order #${input.orderId} is with ${courier}.`,
    channelId: "orders_channel",
    type: "order_dispatched",
    orderId: input.orderId,
    data: baseData("order_dispatched", input.orderId),
  });
}

export async function notifyDeliveredConfirmed(input: {
  orderId: string | number;
  sellerIds: number[];
  customerId?: number;
  saleAmount?: number;
}) {
  if (input.customerId) {
    await pushAndInbox([input.customerId], "user", {
      title: "✅ Order delivered",
      body: `Order #${input.orderId} was delivered. Thanks for shopping with China Shop Sourcing.`,
      channelId: "orders_channel",
      type: "order_delivered",
      orderId: input.orderId,
      data: baseData("order_delivered", input.orderId),
    });
  }
  await pushAndInbox(input.sellerIds, "seller", {
    title: "✅ Order delivered",
    body: `Customer confirmed delivery for order #${input.orderId}.`,
    channelId: "seller_channel",
    type: "seller_order_delivered",
    orderId: input.orderId,
    data: baseData("seller_order_delivered", input.orderId),
  });
  if (input.saleAmount != null && input.saleAmount > 0) {
    await pushAndInbox(input.sellerIds, "seller", {
      title: "💰 Product sale credited",
      body: `UGX ${Math.round(input.saleAmount).toLocaleString()} added to your wallet (sale-${input.orderId}).`,
      channelId: "seller_channel",
      type: "wallet_credit",
      orderId: input.orderId,
      data: baseData("wallet_credit", input.orderId),
    });
  }
}

export async function notifyOrderCancelled(input: {
  orderId: string | number;
  customerId: number;
  sellerIds: number[];
  cancelledBy: "customer" | "seller" | "admin";
  reason?: string;
}) {
  if (input.cancelledBy === "customer") {
    await pushAndInbox(input.sellerIds, "seller", {
      title: `❌ Order #${input.orderId} Cancelled`,
      body: "Customer cancelled their order.",
      channelId: "seller_channel",
      type: "order_cancelled",
      orderId: input.orderId,
      data: baseData("order_cancelled", input.orderId),
    });
    await pushAndInbox([input.customerId], "user", {
      title: "❌ Order Cancelled",
      body: `Your order #${input.orderId} has been cancelled.`,
      channelId: "orders_channel",
      type: "order_cancelled",
      orderId: input.orderId,
      data: baseData("order_cancelled", input.orderId),
    });
  } else {
    await pushAndInbox([input.customerId], "user", {
      title: "❌ Order Cancelled",
      body: input.reason
        ? `Your order #${input.orderId} was cancelled. Reason: ${input.reason}`
        : `Your order #${input.orderId} was cancelled.`,
      channelId: "orders_channel",
      type: "order_cancelled",
      orderId: input.orderId,
      data: baseData("order_cancelled", input.orderId),
    });
    await pushAndInbox(input.sellerIds, "seller", {
      title: `❌ Order #${input.orderId} Cancelled`,
      body:
        input.cancelledBy === "admin"
          ? "Order was cancelled by admin."
          : "Order was cancelled by the seller.",
      channelId: "seller_channel",
      type: "order_cancelled",
      orderId: input.orderId,
      data: baseData("order_cancelled", input.orderId),
    });
  }
}

export async function notifyWithdrawal(input: {
  userId: number;
  netAmount: number;
  phone: string;
  reference: string;
  status: "initiated" | "failed" | "completed";
  error?: string;
}) {
  if (input.status === "failed") {
    await notifyUserIds([input.userId], {
      title: "❌ Withdrawal Failed",
      body: input.error || "Your withdrawal could not be completed.",
      channelId: "seller_channel",
      data: baseData("withdrawal_failed", undefined, {
        reference: input.reference,
      }),
    });
    return;
  }
  await notifyUserIds([input.userId], {
    title:
      input.status === "completed" ? "💸 Withdrawal Completed" : "💸 Withdrawal Initiated",
    body: `UGX ${Math.round(input.netAmount).toLocaleString()} ${
      input.status === "completed" ? "sent" : "is being sent"
    } to ${input.phone}. Ref: ${input.reference}`,
    channelId: "seller_channel",
    data: baseData(
      input.status === "completed" ? "withdrawal_success" : "withdrawal_initiated",
      undefined,
      { reference: input.reference },
    ),
  });
}

export function sellerIdsFromOrder(order: Record<string, unknown>): number[] {
  const fromArray = Array.isArray(order.seller_ids)
    ? (order.seller_ids as unknown[])
        .map((id) => Number(id))
        .filter((id) => Number.isFinite(id) && id > 0)
    : [];
  const payout = Number(order.payout_user_id);
  if (payout > 0 && !fromArray.includes(payout)) fromArray.push(payout);
  return fromArray;
}
