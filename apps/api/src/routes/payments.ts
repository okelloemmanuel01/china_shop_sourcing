import { Router } from "express";
import { query } from "../db/pool.js";
import { requireAuth } from "../middleware/auth.js";
import {
  getIotecConfig,
  iotecCollect,
  pollIotecPayment,
  useIotecMock,
  validateIotecConfig,
} from "../services/iotec.js";
import {
  deliveryTrackingIdForOrder,
  handlePaymentSuccess,
  isDeliveryTrackingId,
} from "../services/settlement.js";

export const paymentsRouter = Router();

paymentsRouter.post("/iotec/collect", requireAuth, async (req, res) => {
  const cfg = getIotecConfig();
  const mock = useIotecMock();
  if (!mock) {
    const configError = validateIotecConfig(cfg);
    if (configError) {
      res.status(500).json({ error: configError });
      return;
    }
  }

  const { order_tracking_id, amount, customer_phone, customer_name, payment_kind } =
    req.body as {
      order_tracking_id: string;
      amount: number;
      customer_phone: string;
      customer_name?: string;
      payment_kind?: "product" | "delivery";
    };

  if (!order_tracking_id || !amount || !customer_phone) {
    res
      .status(400)
      .json({ error: "order_tracking_id, amount, and customer_phone are required" });
    return;
  }

  const trackingId = String(order_tracking_id);
  const kind =
    payment_kind ?? (isDeliveryTrackingId(trackingId) ? "delivery" : "product");

  let orderId: number | null = null;
  const orderKey = isDeliveryTrackingId(trackingId)
    ? trackingId.slice(0, -"-delivery".length)
    : trackingId;
  const orderLookup = await query(
    `SELECT id FROM orders WHERE id = $1 OR order_tracking_id = $2 OR delivery_tracking_id = $2`,
    [Number(orderKey) || 0, orderKey],
  );
  orderId =
    orderLookup.rows[0]?.id != null ? Number(orderLookup.rows[0].id) : null;

  await query(
    `INSERT INTO iotec_payments (tracking_id, payment_kind, order_id, user_id, amount, customer_phone, customer_name, status)
     VALUES ($1, $2, $3, $4, $5, $6, $7, 'processing')
     ON CONFLICT (tracking_id) DO UPDATE SET updated_at = NOW()`,
    [
      trackingId,
      kind,
      orderId,
      req.user!.id,
      Math.round(Number(amount)),
      customer_phone.replace(/[\s\-()]/g, "").trim(),
      customer_name ?? req.user!.name,
    ],
  );

  if (mock) {
    if (
      process.env.NODE_ENV === "production" &&
      process.env.IOTEC_ALLOW_MOCK !== "1"
    ) {
      res.status(503).json({
        error:
          "Mobile Money is in test mode on the server. Configure live IoTec keys or disable IOTEC_MOCK.",
      });
      return;
    }
    const txId = `MOCK_${Date.now()}`;
    await query(
      `UPDATE iotec_payments SET status = 'awaiting_payment', transaction_id = $1, iotec_status = $2, payer = $3, updated_at = NOW()
       WHERE tracking_id = $4`,
      [txId, "Pending", customer_phone, trackingId],
    );

    void (async () => {
      await new Promise((r) => setTimeout(r, 2500));
      await query(
        `UPDATE iotec_payments SET status = 'success', iotec_status = 'Success', updated_at = NOW() WHERE tracking_id = $1`,
        [trackingId],
      );
      try {
        await handlePaymentSuccess(trackingId, txId);
      } catch (err) {
        console.warn("Mock settlement skipped:", err);
      }
    })();

    res.status(202).json({
      trackingId,
      paymentKind: kind,
      status: "awaiting_payment",
      transactionId: txId,
      payer: customer_phone,
      mock: true,
    });
    return;
  }

  try {
    const collection = await iotecCollect(cfg, {
      orderId: trackingId,
      amount,
      customerPhone: customer_phone,
      customerName: customer_name ?? req.user!.name,
    });

    if (!collection.id) {
      await query(
        `UPDATE iotec_payments SET status = 'error', error = $1, updated_at = NOW() WHERE tracking_id = $2`,
        ["IoTec returned no transaction id", trackingId],
      );
      res.status(502).json({ error: "IoTec returned no transaction id" });
      return;
    }

    await query(
      `UPDATE iotec_payments SET status = 'awaiting_payment', transaction_id = $1, iotec_status = $2, payer = $3, updated_at = NOW()
       WHERE tracking_id = $4`,
      [collection.id, collection.status ?? "Pending", collection.payer, trackingId],
    );

    void (async () => {
      const poll = await pollIotecPayment(cfg, collection.id!, async (iotecStatus) => {
        await query(
          `UPDATE iotec_payments SET iotec_status = $1, updated_at = NOW() WHERE tracking_id = $2`,
          [iotecStatus, trackingId],
        );
      });
      const finalStatus =
        poll.status === "success"
          ? "success"
          : poll.status === "failed"
            ? "failed"
            : "timeout";
      await query(
        `UPDATE iotec_payments SET status = $1, iotec_status = $2, error = $3, updated_at = NOW() WHERE tracking_id = $4`,
        [finalStatus, poll.iotecStatus ?? null, poll.error ?? null, trackingId],
      );
      if (finalStatus === "success") {
        await handlePaymentSuccess(trackingId, collection.id);
      }
    })();

    res.status(202).json({
      trackingId,
      paymentKind: kind,
      status: "awaiting_payment",
      transactionId: collection.id,
      payer: collection.payer,
      deliveryTrackingId: orderId
        ? deliveryTrackingIdForOrder(orderId)
        : undefined,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    await query(
      `UPDATE iotec_payments SET status = 'error', error = $1, updated_at = NOW() WHERE tracking_id = $2`,
      [message, trackingId],
    );
    res.status(502).json({ error: message });
  }
});

paymentsRouter.get("/iotec/:trackingId", requireAuth, async (req, res) => {
  const result = await query(`SELECT * FROM iotec_payments WHERE tracking_id = $1`, [
    req.params.trackingId,
  ]);
  if (!result.rows[0]) {
    res.status(404).json({ error: "Payment not found" });
    return;
  }
  const row = result.rows[0];
  res.json({
    trackingId: row.tracking_id,
    paymentKind: row.payment_kind,
    status: row.status,
    transactionId: row.transaction_id,
    iotecStatus: row.iotec_status,
    payer: row.payer,
    error: row.error,
    amount: Number(row.amount),
    mock: useIotecMock(),
  });
});
