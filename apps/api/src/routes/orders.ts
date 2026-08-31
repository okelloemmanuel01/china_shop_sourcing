import { Router } from "express";
import { isLocalSqlite, query } from "../db/pool.js";
import { admin, initFirebaseAdmin } from "../firebase-admin.js";
import { requireAuth } from "../middleware/auth.js";
import {
  deliveryTrackingIdForOrder,
  settleProductPayment,
  creditSellerOnDeliveryConfirm,
  resolveSellerId,
} from "../services/settlement.js";
import {
  notifyNewOrder,
  notifyDeliveryFeeQuoted,
  notifyOrderDispatched,
  notifyDeliveredConfirmed,
  notifyOrderCancelled,
  sellerIdsFromOrder,
} from "../services/fcm.js";

function parseQuoteAmount(value: unknown): number | null {
  if (typeof value === "string" && /^\s*free\s*$/i.test(value.trim())) {
    return 0;
  }
  const amount = Number(value);
  if (!Number.isFinite(amount) || amount < 0) return null;
  return Math.round(amount);
}

export const ordersRouter = Router();

function samePhone(left?: string | null, right?: string | null): boolean {
  const a = (left ?? "").replace(/\D/g, "").slice(-9);
  const b = (right ?? "").replace(/\D/g, "").slice(-9);
  return a.length >= 9 && a === b;
}

function buyerOwnsOrder(
  order: { userId: number; phone?: string },
  user: { id: number; phone?: string },
  phoneHint?: string,
): boolean {
  if (order.userId === user.id) return true;
  const phones = [user.phone, phoneHint].filter(Boolean) as string[];
  return phones.some((phone) => samePhone(order.phone, phone));
}

async function loadOrderItems(orderId: string | number) {
  const items = await query(
    `SELECT * FROM order_items WHERE order_id = $1 ORDER BY id ASC`,
    [orderId],
  );
  return items.rows.map((item) => ({
    productId: String(item.product_id),
    productName: String(item.product_name),
    shopId: Number(item.shop_id) || 0,
    quantity: Number(item.quantity) || 1,
    price: Number(item.price) || 0,
    image: item.product_image?.toString(),
  }));
}

function mapOrder(row: Record<string, unknown>, items: Awaited<ReturnType<typeof loadOrderItems>>) {
  return {
    id: String(row.id),
    userId: Number(row.user_id) || 0,
    totalAmount: Number(row.total_amount) || 0,
    productTotal: Number(row.product_total) || 0,
    status: String(row.order_status ?? "awaiting_payment"),
    deliveryAddress: String(row.delivery_address ?? ""),
    deliveryArea: String(row.delivery_area ?? ""),
    createdAt: row.created_at instanceof Date
      ? row.created_at.toISOString()
      : String(row.created_at ?? new Date().toISOString()),
    shopId: row.shop_id != null ? Number(row.shop_id) : undefined,
    shopName: row.shop_name?.toString(),
    sellerIds: Array.isArray(row.seller_ids)
      ? (row.seller_ids as unknown[]).map((id) => Number(id)).filter((id) => !Number.isNaN(id))
      : undefined,
    transportFee: Number(row.transport_fee) || 0,
    deliveryFeeAmount: Number(row.delivery_fee_amount) || 0,
    deliveryFeeStatus: String(row.delivery_fee_status ?? "none"),
    courierName: row.courier_name?.toString(),
    courierPhone: row.courier_phone?.toString(),
    courierNotes: row.courier_notes?.toString(),
    orderTrackingId: row.order_tracking_id?.toString(),
    deliveryTrackingId: row.delivery_tracking_id?.toString(),
    paymentMethod: row.payment_method?.toString(),
    paymentStatus: row.payment_status?.toString(),
    phone: row.phone?.toString(),
    customerName: row.customer_name?.toString(),
    items,
  };
}

async function getOrderRow(orderId: string) {
  const result = await query(`SELECT * FROM orders WHERE id = $1`, [orderId]);
  return result.rows[0] as Record<string, unknown> | undefined;
}

async function sellerIdFromFirestoreShop(shopId: number): Promise<number | null> {
  try {
    initFirebaseAdmin();
    const db = admin.firestore();
    const direct = await db.collection("shops").doc(String(shopId)).get();
    const fromDoc = Number(direct.data()?.seller_id ?? direct.data()?.sellerId);
    if (fromDoc > 0) return fromDoc;
    const snap = await db.collection("shops").where("id", "==", shopId).limit(1).get();
    const data = snap.docs[0]?.data();
    const fromQuery = Number(data?.seller_id ?? data?.sellerId);
    return fromQuery > 0 ? fromQuery : null;
  } catch (err) {
    console.warn("Firestore shop seller lookup failed:", err);
    return null;
  }
}

async function resolveNewOrderSellerIds(input: {
  sellerIds?: number[];
  shopId?: number;
  shopName?: string;
}): Promise<number[]> {
  const fromBody = [
    ...new Set(
      (input.sellerIds ?? []).map((id) => Number(id)).filter((id) => id > 0),
    ),
  ];
  if (fromBody.length) return fromBody;

  if (input.shopId) {
    try {
      const shop = await query(`SELECT seller_id FROM shops WHERE id = $1`, [
        input.shopId,
      ]);
      const sellerId = Number(shop.rows[0]?.seller_id);
      if (sellerId > 0) return [sellerId];
    } catch (err) {
      console.warn("Shop seller lookup failed:", err);
    }
    const firestoreSeller = await sellerIdFromFirestoreShop(input.shopId);
    if (firestoreSeller) return [firestoreSeller];
  }

  const resolved = await resolveSellerId({
    shop_id: input.shopId,
    shop_name: input.shopName,
    seller_ids: [],
  });
  return resolved ? [resolved] : [];
}

async function sellerOwnsOrder(userId: number, order: Record<string, unknown>): Promise<boolean> {
  const sellerIds = Array.isArray(order.seller_ids)
    ? (order.seller_ids as unknown[])
        .map((id) => Number(id))
        .filter((id) => Number.isFinite(id) && id > 0)
    : [];
  if (sellerIds.includes(userId)) return true;

  const shopId = Number(order.shop_id);
  if (shopId > 0) {
    try {
      const shop = await query(`SELECT seller_id FROM shops WHERE id = $1`, [shopId]);
      const shopSellerId = Number(shop.rows[0]?.seller_id);
      if (shopSellerId > 0 && shopSellerId === userId) return true;
      if (shopSellerId > 0 && sellerIds.includes(shopSellerId)) return true;
    } catch {
      // Local JSON store has no shops mirror — fall through to seller_ids / Firestore.
    }
    if (isLocalSqlite()) {
      const fsSellerId = await sellerIdFromFirestoreShop(shopId);
      if (fsSellerId != null && (fsSellerId === userId || sellerIds.includes(fsSellerId))) {
        return true;
      }
    }
  }

  if (isLocalSqlite() && sellerIds.length > 0) {
    return sellerIds.includes(userId);
  }

  return false;
}

ordersRouter.get("/", requireAuth, async (req, res) => {
  const user = req.user!;
  const scope = String(req.query.scope ?? "").toLowerCase();
  const phoneHint = req.query.phone?.toString();
  let sql = `SELECT * FROM orders`;
  const params: unknown[] = [];

  // Local JSON store has no shops mirror and user ids can differ from Firestore.
  // Return the full list there and let the client scope by userId / shop / phone.
  if (!isLocalSqlite()) {
    if (scope === "buyer") {
      sql += ` WHERE user_id = $1`;
      params.push(user.id);
    } else if (user.role === "user") {
      sql += ` WHERE user_id = $1`;
      params.push(user.id);
    } else if (user.role === "seller") {
      // payout_user_id is stamped on quote-delivery/settlement even when the
      // order was created without seller_ids (e.g. older mobile clients), so
      // include it here too — otherwise a seller who already interacted with
      // (and was paid for) an order can still see it vanish from their list.
      sql += ` WHERE $1 = ANY(seller_ids) OR shop_id IN (SELECT id FROM shops WHERE seller_id = $1) OR user_id = $1 OR payout_user_id = $1`;
      params.push(user.id);
    }
  }

  sql += ` ORDER BY created_at DESC LIMIT 200`;
  const result = await query(sql, params);
  let orders = await Promise.all(
    result.rows.map(async (row) => mapOrder(row, await loadOrderItems(row.id))),
  );
  if (scope === "buyer") {
    orders = orders.filter((order) => buyerOwnsOrder(order, user, phoneHint));
  } else if (scope === "seller" || (user.role === "seller" && isLocalSqlite())) {
    const owned: typeof orders = [];
    for (let i = 0; i < orders.length; i++) {
      const row = result.rows[i];
      if (await sellerOwnsOrder(user.id, row as Record<string, unknown>)) {
        owned.push(orders[i]!);
      }
    }
    orders = owned;
  } else if (user.role === "user" && isLocalSqlite()) {
    orders = orders.filter((order) => buyerOwnsOrder(order, user, phoneHint));
  }
  res.json(orders);
});

ordersRouter.get("/:id", requireAuth, async (req, res) => {
  const orderId = String(req.params.id);
  const row = await getOrderRow(orderId);
  if (!row) {
    res.status(404).json({ error: "Order not found" });
    return;
  }
  const items = await loadOrderItems(orderId);
  res.json(mapOrder(row, items));
});

ordersRouter.post("/", requireAuth, async (req, res) => {
  const user = req.user!;
  const body = req.body as {
    id?: number;
    items?: Array<{
      product_id: string;
      product_name: string;
      product_image?: string;
      shop_id: number;
      shop_name?: string;
      quantity: number;
      price: number;
    }>;
    shop_id?: number;
    shop_name?: string;
    seller_ids?: number[];
    total_amount?: number;
    product_total?: number;
    delivery_address: string;
    delivery_area?: string;
    delivery_notes?: string;
    delivery_latitude?: number;
    delivery_longitude?: number;
    phone?: string;
    customer_name?: string;
    payment_method?: string;
    payment_status?: string;
    payment_transaction_id?: string;
    order_tracking_id?: string;
    order_status?: string;
    source?: string;
  };

  if (!body.items?.length) {
    res.status(400).json({ error: "Order must include items" });
    return;
  }

  const orderId = body.id ?? Date.now();
  const productTotal =
    body.product_total ??
    body.items.reduce((sum, i) => sum + i.price * i.quantity, 0);
  const totalAmount = body.total_amount ?? productTotal;
  const trackingId = body.order_tracking_id ?? String(orderId);
  const paymentStatus = body.payment_status ?? "pending";
  const paymentMethod = String(body.payment_method ?? "iotec_pay");
  if (paymentMethod === "cash_on_delivery") {
    res.status(400).json({
      error: "Cash on delivery is not available. Pay with Mobile Money.",
    });
    return;
  }
  const orderStatus =
    body.order_status ??
    (paymentStatus === "paid" ? "received" : "awaiting_payment");
  const shopId = body.shop_id ?? body.items[0].shop_id;
  const shopName = body.shop_name ?? body.items[0].shop_name ?? "Shop";
  const sellerIds = await resolveNewOrderSellerIds({
    sellerIds: body.seller_ids,
    shopId,
    shopName,
  });

  await query(
    `INSERT INTO orders (
      id, user_id, shop_id, shop_name, seller_ids, total_amount, product_total,
      transport_fee, delivery_fee_amount, delivery_fee_status,
      admin_commission, seller_amount, delivery_address, delivery_area,
      delivery_notes, delivery_latitude, delivery_longitude, phone, customer_name,
      payment_method, payment_status, payment_transaction_id, order_tracking_id,
      delivery_tracking_id, order_status, source
    ) VALUES (
      $1,$2,$3,$4,$5,$6,$7,0,0,'none',$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20,$21,$22,$23
    )`,
    [
      orderId,
      user.id,
      shopId,
      shopName,
      sellerIds,
      totalAmount,
      productTotal,
      productTotal * 0.08,
      productTotal * 0.9,
      body.delivery_address,
      body.delivery_area ?? "",
      body.delivery_notes ?? null,
      body.delivery_latitude ?? null,
      body.delivery_longitude ?? null,
      body.phone ?? null,
      body.customer_name ?? user.name,
      paymentMethod,
      paymentStatus,
      body.payment_transaction_id ?? null,
      trackingId,
      deliveryTrackingIdForOrder(orderId),
      orderStatus,
      body.source ?? "api",
    ],
  );

  for (const item of body.items) {
    await query(
      `INSERT INTO order_items (order_id, product_id, product_name, product_image, shop_id, shop_name, quantity, price)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
      [
        orderId,
        item.product_id,
        item.product_name,
        item.product_image ?? null,
        item.shop_id,
        item.shop_name ?? null,
        item.quantity,
        item.price,
      ],
    );
  }

  if (paymentStatus === "paid") {
    await settleProductPayment(orderId, body.payment_transaction_id ?? undefined);
  }

  void notifyNewOrder({
    orderId,
    customerId: user.id,
    customerName: body.customer_name ?? user.name,
    amount: totalAmount,
    sellerIds,
    shopName,
  }).catch((err) => console.warn("FCM new order failed:", err));

  res.status(201).json({ id: orderId, orderTrackingId: trackingId });
});

ordersRouter.post("/:id/quote-delivery", requireAuth, async (req, res) => {
  const orderId = String(req.params.id);
  const order = await getOrderRow(orderId);
  if (!order) {
    res.status(404).json({ error: "Order not found" });
    return;
  }
  if (req.user!.role !== "seller" && req.user!.role !== "admin") {
    res.status(403).json({ error: "Only sellers can quote delivery" });
    return;
  }
  if (
    req.user!.role === "seller" &&
    !(await sellerOwnsOrder(req.user!.id, order))
  ) {
    res.status(403).json({ error: "This order is not for your shop" });
    return;
  }

  const { amount, courier_name, courier_phone, courier_notes } = req.body as {
    amount?: unknown;
    courier_name?: string;
    courier_phone?: string;
    courier_notes?: string;
  };
  const quoted = parseQuoteAmount(amount);
  if (quoted == null) {
    res.status(400).json({ error: "Enter a delivery fee, 0, or free" });
    return;
  }
  if (!["received", "delivery_quoted"].includes(String(order.order_status))) {
    res.status(400).json({ error: "Order must be received before quoting delivery" });
    return;
  }

  const free = quoted === 0;
  const feeStatus = free ? "paid" : "quoted";
  const orderStatus = free ? "delivery_paid" : "delivery_quoted";

  await query(
    `UPDATE orders SET
       delivery_fee_amount = $1,
       delivery_fee_status = $2,
       order_status = $3,
       courier_name = COALESCE($4, courier_name),
       courier_phone = COALESCE($5, courier_phone),
       courier_notes = COALESCE($6, courier_notes),
       payout_user_id = $7,
       updated_at = NOW()
     WHERE id = $8`,
    [
      quoted,
      feeStatus,
      orderStatus,
      courier_name ?? null,
      courier_phone ?? null,
      courier_notes ?? null,
      req.user!.id,
      orderId,
    ],
  );

  void notifyDeliveryFeeQuoted({
    orderId,
    customerId: Number(order.user_id) || 0,
    sellerId: req.user!.id,
    amount: quoted,
  }).catch((err) => console.warn("FCM delivery quote failed:", err));

  res.json({
    ok: true,
    free,
    status: orderStatus,
    deliveryFeeAmount: quoted,
    deliveryTrackingId: deliveryTrackingIdForOrder(orderId),
  });
});

ordersRouter.post("/:id/dispatch", requireAuth, async (req, res) => {
  const orderId = String(req.params.id);
  const order = await getOrderRow(orderId);
  if (!order) {
    res.status(404).json({ error: "Order not found" });
    return;
  }
  if (req.user!.role !== "seller" && req.user!.role !== "admin") {
    res.status(403).json({ error: "Only sellers can dispatch" });
    return;
  }
  if (req.user!.role === "seller" && !(await sellerOwnsOrder(req.user!.id, order))) {
    res.status(403).json({ error: "Forbidden" });
    return;
  }
  if (String(order.delivery_fee_status) !== "paid") {
    res.status(400).json({ error: "Delivery fee must be paid before dispatch" });
    return;
  }

  const { courier_name, courier_phone, courier_notes } = req.body as {
    courier_name?: string;
    courier_phone?: string;
    courier_notes?: string;
  };

  await query(
    `UPDATE orders SET
       order_status = 'on_for_delivery',
       courier_name = COALESCE($1, courier_name),
       courier_phone = COALESCE($2, courier_phone),
       courier_notes = COALESCE($3, courier_notes),
       updated_at = NOW()
     WHERE id = $4`,
    [courier_name ?? null, courier_phone ?? null, courier_notes ?? null, orderId],
  );

  void notifyOrderDispatched({
    orderId,
    customerId: Number(order.user_id) || 0,
    courierName: courier_name ?? order.courier_name?.toString(),
    courierPhone: courier_phone ?? order.courier_phone?.toString(),
  }).catch((err) => console.warn("FCM dispatch failed:", err));

  res.json({ ok: true });
});

ordersRouter.post("/:id/confirm-delivered", requireAuth, async (req, res) => {
  const orderId = String(req.params.id);
  const order = await getOrderRow(orderId);
  if (!order) {
    res.status(404).json({ error: "Order not found" });
    return;
  }
  const user = req.user!;
  const ownsOrder =
    Number(order.user_id) === user.id ||
    buyerOwnsOrder(
      {
        userId: Number(order.user_id) || 0,
        phone: order.phone?.toString(),
      },
      user,
    );
  if (!ownsOrder && user.role !== "admin") {
    res.status(403).json({ error: "Forbidden" });
    return;
  }
  if (String(order.order_status) !== "on_for_delivery") {
    res.status(400).json({ error: "Order must be on_for_delivery to confirm delivery" });
    return;
  }

  await query(
    `UPDATE orders SET order_status = 'delivered', updated_at = NOW() WHERE id = $1`,
    [orderId],
  );

  try {
    await creditSellerOnDeliveryConfirm(orderId);
  } catch (err) {
    console.warn("Seller wallet credit failed:", err);
  }

  const sellerId = await resolveSellerId(order);
  const sellerIds = sellerIdsFromOrder(order);
  if (sellerId && !sellerIds.includes(sellerId)) sellerIds.push(sellerId);
  const saleAmount =
    Number(order.seller_amount) ||
    Math.round(Number(order.product_total || 0) * 0.9);
  void notifyDeliveredConfirmed({
    orderId,
    sellerIds,
    customerId: Number(order.user_id) || 0,
    saleAmount,
  }).catch((err) => console.warn("FCM delivered failed:", err));

  res.json({ ok: true });
});

ordersRouter.patch("/:id/status", requireAuth, async (req, res) => {
  const { order_status } = req.body as { order_status?: string };
  if (!order_status) {
    res.status(400).json({ error: "order_status is required" });
    return;
  }

  const user = req.user!;
  const orderId = String(req.params.id);
  const order = await getOrderRow(orderId);
  if (!order) {
    res.status(404).json({ error: "Order not found" });
    return;
  }

  const allowedStatuses = ["cancelled"];
  if (!allowedStatuses.includes(order_status)) {
    res.status(400).json({ error: "Use dedicated endpoints for order transitions" });
    return;
  }

  const allowed =
    user.role === "admin" ||
    (user.role === "seller" && (await sellerOwnsOrder(user.id, order))) ||
    (user.role === "user" && Number(order.user_id) === user.id);

  if (!allowed) {
    res.status(403).json({ error: "Forbidden" });
    return;
  }

  await query(
    `UPDATE orders SET order_status = $1, updated_at = NOW() WHERE id = $2`,
    [order_status, orderId],
  );

  if (order_status === "cancelled") {
    const cancelledBy =
      user.role === "user"
        ? "customer"
        : user.role === "seller"
          ? "seller"
          : "admin";
    void notifyOrderCancelled({
      orderId,
      customerId: Number(order.user_id) || 0,
      sellerIds: sellerIdsFromOrder(order),
      cancelledBy,
    }).catch((err) => console.warn("FCM cancel failed:", err));
  }

  res.json({ ok: true });
});
