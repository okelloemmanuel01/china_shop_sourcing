import { Router } from "express";
import { isLocalSqlite, query } from "../db/pool.js";
import { admin, initFirebaseAdmin } from "../firebase-admin.js";
import { requireAuth, requireRole } from "../middleware/auth.js";
import {
  getIotecConfig,
  iotecDisburse,
  normalizeForMobileMoney,
  useIotecMock,
  validateIotecConfig,
} from "../services/iotec.js";
import { notifyWithdrawal } from "../services/fcm.js";
import { maskEmail, sendMail } from "../services/mail.js";
import { MAX_WITHDRAWAL, withdrawalFeeParts } from "../services/money.js";
import { listAdminIds } from "../services/notifications.js";
import {
  consumeWithdrawalOtp,
  createWithdrawalOtp,
  WITHDRAWAL_OTP_TTL_MS,
} from "../services/withdrawalOtp.js";

async function readMinAmounts() {
  try {
    const result = await query<{ key: string; value: string }>(
      `SELECT key, value FROM app_settings WHERE key = ANY($1)`,
      [["min_withdrawal", "min_withdrawal_user"]],
    );
    const map = new Map(result.rows.map((r) => [r.key, r.value]));
    return {
      minSeller: Number(map.get("min_withdrawal") ?? 5000),
      minUser: Number(map.get("min_withdrawal_user") ?? 15000),
    };
  } catch {
    return { minSeller: 5000, minUser: 15000 };
  }
}

function mapWithdrawal(row: Record<string, unknown>) {
  return {
    id: String(row.id),
    userId: Number(row.user_id),
    amount: Number(row.amount),
    fee: Number(row.fee),
    netAmount: Number(row.net_amount),
    phone: String(row.phone ?? ""),
    status: String(row.status ?? "pending"),
    reference: row.reference ? String(row.reference) : undefined,
    createdAt:
      row.created_at instanceof Date
        ? row.created_at.toISOString()
        : String(row.created_at ?? ""),
    processedAt:
      row.processed_at instanceof Date
        ? row.processed_at.toISOString()
        : row.processed_at
          ? String(row.processed_at)
          : undefined,
    userName: row.user_name ? String(row.user_name) : undefined,
    userEmail: row.user_email ? String(row.user_email) : undefined,
    userRole: row.user_role ? String(row.user_role) : undefined,
  };
}

async function platformOwnerId(userId: number, role: string) {
  if (role !== "admin") return userId;
  const ids = await listAdminIds();
  return ids[0] ?? userId;
}

async function payoutWithdrawal(row: {
  id: string | number;
  netAmount: number;
  phone: string;
  reference: string;
  userId: number;
}) {
  const cfg = getIotecConfig();
  const mock = useIotecMock();
  if (!mock) {
    const configError = validateIotecConfig(cfg);
    if (configError) throw new Error(configError);
  }

  let iotecId: string | undefined = `MOCK_WD_${Date.now()}`;
  let iotecStatus = "Success";
  if (!mock) {
    const disbursement = await iotecDisburse(cfg, {
      reference: row.reference,
      amount: row.netAmount,
      payeePhone: row.phone,
    });
    iotecId = disbursement.id;
    iotecStatus = String(disbursement.status || "Pending");
  }

  const status = mock ? "completed" : "processing";
  await query(
    `UPDATE withdrawals SET status = $1, iotec_id = $2, iotec_response = $3, processed_at = NOW(), updated_at = NOW()
     WHERE id = $4`,
    [status, iotecId ?? null, iotecStatus, row.id],
  );
  if (mock) {
    await query(
      `UPDATE wallet_transactions SET status = 'completed' WHERE reference = $1`,
      [row.reference],
    );
  }
  void notifyWithdrawal({
    userId: row.userId,
    netAmount: row.netAmount,
    phone: row.phone,
    reference: row.reference,
    status: mock ? "completed" : "initiated",
  }).catch((err) => console.warn("FCM withdrawal notify failed:", err));

  return { status, mock, iotecId };
}

async function refundWithdrawal(row: {
  userId: number;
  amount: number;
  reference: string;
  id: string | number;
  reason: string;
}) {
  await query(
    `UPDATE wallets SET balance = balance + $1, total_withdrawn = total_withdrawn - $1, updated_at = NOW()
     WHERE user_id = $2`,
    [row.amount, row.userId],
  );
  await query(
    `UPDATE withdrawals SET status = 'rejected', iotec_response = $1, updated_at = NOW() WHERE id = $2`,
    [row.reason, row.id],
  );
  await query(
    `UPDATE wallet_transactions SET status = 'failed' WHERE reference = $1`,
    [row.reference],
  );
}

async function mirrorWithdrawalToFirestore(row: {
  id: string | number;
  userId: number;
  amount: number;
  fee: number;
  netAmount: number;
  phone: string;
  status: string;
  reference: string;
  userName?: string;
  userEmail?: string;
  userRole?: string;
}) {
  try {
    initFirebaseAdmin();
    await admin.firestore().collection("withdrawals").doc(String(row.id)).set(
      {
        id: row.id,
        user_id: row.userId,
        amount: row.amount,
        fee: row.fee,
        net_amount: row.netAmount,
        phone: row.phone,
        status: row.status,
        reference: row.reference,
        email_verified: row.userRole === "seller",
        user_name: row.userName ?? null,
        user_email: row.userEmail ?? null,
        user_role: row.userRole ?? null,
        created_at: new Date().toISOString(),
        updated_at: new Date().toISOString(),
      },
      { merge: true },
    );
  } catch (err) {
    console.warn("Firestore withdrawal mirror failed:", err);
  }
}

async function isSellerAccount(user: {
  role: string;
  firebaseUid: string;
}): Promise<boolean> {
  if (user.role === "seller" || user.role === "admin") return true;
  try {
    initFirebaseAdmin();
    const db = admin.firestore();
    const [doc, app] = await Promise.all([
      db.collection("users").doc(user.firebaseUid).get(),
      db.collection("seller_applications").doc(user.firebaseUid).get(),
    ]);
    const role = String(
      app.data()?.role ?? doc.data()?.role ?? "",
    ).toLowerCase();
    return role === "seller";
  } catch {
    return false;
  }
}

export const withdrawalsRouter = Router();

withdrawalsRouter.post("/otp", requireAuth, async (req, res) => {
  const user = req.user!;
  const seller = await isSellerAccount(user);
  if (!seller) {
    res.status(403).json({ error: "Only sellers confirm withdrawals by email." });
    return;
  }
  const email = (user.email || req.firebaseEmail || "").trim();
  if (!email || !email.includes("@")) {
    res.status(400).json({ error: "Your seller account has no email address." });
    return;
  }

  const { amount, phone } = req.body as { amount?: number; phone?: string };
  const { requested, netAmount, maxExceeded } = withdrawalFeeParts(amount ?? 0);
  if (!requested || requested <= 0) {
    res.status(400).json({ error: "amount is required" });
    return;
  }
  if (!phone?.trim()) {
    res.status(400).json({ error: "Mobile money phone is required" });
    return;
  }
  if (maxExceeded) {
    res.status(400).json({
      error: `Maximum withdrawal is UGX ${MAX_WITHDRAWAL.toLocaleString()}`,
    });
    return;
  }
  if (netAmount <= 0) {
    res.status(400).json({ error: "Amount is too small after the withdrawal fee" });
    return;
  }

  const mins = await readMinAmounts();
  if (requested < mins.minSeller) {
    res.status(400).json({
      error: `Minimum withdrawal is UGX ${mins.minSeller.toLocaleString()}`,
    });
    return;
  }

  const cfg = getIotecConfig();
  const normalizedPhone = normalizeForMobileMoney(phone, cfg.testPhone || "0111777777");
  if (normalizedPhone.length < 10) {
    res.status(400).json({ error: "Enter a valid mobile money number" });
    return;
  }

  const ownerId = await platformOwnerId(user.id, user.role);
  const wallet = await query(`SELECT * FROM wallets WHERE user_id = $1`, [ownerId]);
  const balance = Number(wallet.rows[0]?.balance ?? 0);
  if (requested > balance) {
    res.status(400).json({ error: "Insufficient wallet balance" });
    return;
  }

  try {
    const otp = createWithdrawalOtp({
      userId: ownerId,
      uid: user.firebaseUid,
      email,
      amount: requested,
      phone: normalizedPhone,
    });
    await sendMail({
      to: email,
      subject: "China Shop Sourcing withdrawal code",
      text: [
        `Hi ${user.name || "seller"},`,
        "",
        `Your withdrawal verification code is ${otp.code}.`,
        `Amount: UGX ${requested.toLocaleString()}`,
        `Mobile Money: ${normalizedPhone}`,
        "",
        "This code expires in 1 minute.",
        "If you did not request this withdrawal, ignore this email.",
      ].join("\n"),
    });
    res.json({
      ok: true,
      email: maskEmail(email),
      expiresInSeconds: Math.round(WITHDRAWAL_OTP_TTL_MS / 1000),
    });
  } catch (err) {
    res.status(400).json({
      error: err instanceof Error ? err.message : "Could not send verification code",
    });
  }
});

withdrawalsRouter.get("/", requireAuth, requireRole("admin"), async (_req, res) => {
  const result = await query(
    `SELECT w.*, u.name AS user_name, u.email AS user_email, u.role AS user_role
     FROM withdrawals w
     LEFT JOIN users u ON u.id = w.user_id
     ORDER BY w.created_at DESC
     LIMIT 500`,
  );
  res.json(result.rows.map((row) => mapWithdrawal(row as Record<string, unknown>)));
});

withdrawalsRouter.get("/me", requireAuth, async (req, res) => {
  const ownerId = await platformOwnerId(req.user!.id, req.user!.role);
  const result = await query(
    `SELECT * FROM withdrawals WHERE user_id = $1 ORDER BY created_at DESC LIMIT 100`,
    [ownerId],
  );
  res.json(result.rows.map((row) => mapWithdrawal(row as Record<string, unknown>)));
});

withdrawalsRouter.post("/", requireAuth, async (req, res) => {
  const user = req.user!;
  if (user.role !== "seller" && user.role !== "admin" && user.role !== "user") {
    res.status(403).json({ error: "Forbidden" });
    return;
  }

  const { amount, phone, code } = req.body as {
    amount?: number;
    phone?: string;
    code?: string;
  };
  const { requested, fee, netAmount, maxExceeded } = withdrawalFeeParts(amount ?? 0);
  if (!requested || requested <= 0) {
    res.status(400).json({ error: "amount is required" });
    return;
  }
  if (!phone?.trim()) {
    res.status(400).json({ error: "Mobile money phone is required" });
    return;
  }
  if (maxExceeded) {
    res.status(400).json({
      error: `Maximum withdrawal is UGX ${MAX_WITHDRAWAL.toLocaleString()}`,
    });
    return;
  }
  if (netAmount <= 0) {
    res.status(400).json({ error: "Amount is too small after the withdrawal fee" });
    return;
  }

  const mins = await readMinAmounts();
  const minAmount = user.role === "user" ? mins.minUser : mins.minSeller;
  if (requested < minAmount) {
    res.status(400).json({
      error: `Minimum withdrawal is UGX ${minAmount.toLocaleString()}`,
    });
    return;
  }

  const cfg = getIotecConfig();
  const normalizedPhone = normalizeForMobileMoney(phone, cfg.testPhone || "0111777777");
  if (normalizedPhone.length < 10) {
    res.status(400).json({ error: "Enter a valid mobile money number" });
    return;
  }

  const ownerId = await platformOwnerId(user.id, user.role);
  const seller = await isSellerAccount(user);
  if (seller) {
    try {
      consumeWithdrawalOtp({
        userId: ownerId,
        code: String(code ?? ""),
        amount: requested,
        phone: normalizedPhone,
      });
    } catch (err) {
      res.status(400).json({
        error: err instanceof Error ? err.message : "Invalid verification code",
      });
      return;
    }
  }
  await query(
    `INSERT INTO wallets (user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING`,
    [ownerId],
  );
  const wallet = await query(`SELECT * FROM wallets WHERE user_id = $1`, [ownerId]);
  const balance = Number(wallet.rows[0]?.balance ?? 0);
  if (requested > balance) {
    res.status(400).json({ error: "Insufficient wallet balance" });
    return;
  }

  const needsApproval = user.role === "seller" || user.role === "user" || seller;
  const reference = `WD_${ownerId}_${Date.now()}`;
  const withdrawalId = Date.now();
  const initialStatus = needsApproval ? "pending" : "processing";

  await query(
    `UPDATE wallets SET balance = balance - $1, total_withdrawn = total_withdrawn + $1, updated_at = NOW()
     WHERE user_id = $2`,
    [requested, ownerId],
  );

  await query(
    `INSERT INTO withdrawals (id, user_id, amount, fee, net_amount, phone, status, reference, created_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NOW())`,
    [
      withdrawalId,
      ownerId,
      requested,
      fee,
      netAmount,
      normalizedPhone,
      initialStatus,
      reference,
    ],
  );

  await query(
    `INSERT INTO wallet_transactions (user_id, order_id, type, amount, status, reference)
     VALUES ($1, NULL, 'withdrawal', $2, $3, $4)`,
    [ownerId, -requested, initialStatus, reference],
  );

  void mirrorWithdrawalToFirestore({
    id: withdrawalId,
    userId: ownerId,
    amount: requested,
    fee,
    netAmount,
    phone: normalizedPhone,
    status: initialStatus,
    reference,
    userName: user.name,
    userEmail: user.email,
        userRole: seller ? "seller" : user.role,
  });

  if (needsApproval) {
    res.status(201).json({
      ok: true,
      reference,
      amount: requested,
      fee,
      netAmount,
      phone: normalizedPhone,
      status: "pending",
      emailVerified: seller || undefined,
      local: isLocalSqlite() || undefined,
    });
    return;
  }

  try {
    const paid = await payoutWithdrawal({
      id: withdrawalId,
      netAmount,
      phone: normalizedPhone,
      reference,
      userId: ownerId,
    });
    res.status(201).json({
      ok: true,
      reference,
      amount: requested,
      fee,
      netAmount,
      phone: normalizedPhone,
      status: paid.status,
      mock: paid.mock || undefined,
      local: isLocalSqlite() || undefined,
    });
  } catch (err) {
    await refundWithdrawal({
      userId: ownerId,
      amount: requested,
      reference,
      id: withdrawalId,
      reason: err instanceof Error ? err.message : "Disbursement failed",
    });
    await query(
      `UPDATE withdrawals SET status = 'failed', updated_at = NOW() WHERE id = $1`,
      [withdrawalId],
    );
    void notifyWithdrawal({
      userId: user.id,
      netAmount,
      phone: normalizedPhone,
      reference,
      status: "failed",
      error: err instanceof Error ? err.message : "Disbursement failed",
    }).catch((e) => console.warn("FCM withdrawal fail notify:", e));
    res.status(502).json({
      error: err instanceof Error ? err.message : "Disbursement failed",
    });
  }
});

withdrawalsRouter.patch(
  "/:id/approve",
  requireAuth,
  requireRole("admin"),
  async (req, res) => {
    const result = await query(`SELECT * FROM withdrawals WHERE id = $1`, [req.params.id]);
    const row = result.rows[0];
    if (!row) {
      res.status(404).json({ error: "Withdrawal not found" });
      return;
    }
    if (String(row.status) !== "pending") {
      res.status(400).json({ error: "This withdrawal is not waiting for approval" });
      return;
    }
    try {
      const paid = await payoutWithdrawal({
        id: row.id,
        netAmount: Number(row.net_amount),
        phone: String(row.phone),
        reference: String(row.reference),
        userId: Number(row.user_id),
      });
      res.json({
        ok: true,
        status: paid.status,
        mock: paid.mock || undefined,
      });
    } catch (err) {
      res.status(502).json({
        error: err instanceof Error ? err.message : "Disbursement failed",
      });
    }
  },
);

withdrawalsRouter.patch(
  "/:id/reject",
  requireAuth,
  requireRole("admin"),
  async (req, res) => {
    const result = await query(`SELECT * FROM withdrawals WHERE id = $1`, [req.params.id]);
    const row = result.rows[0];
    if (!row) {
      res.status(404).json({ error: "Withdrawal not found" });
      return;
    }
    if (String(row.status) !== "pending") {
      res.status(400).json({ error: "This withdrawal is not waiting for approval" });
      return;
    }
    const reason =
      typeof req.body?.reason === "string" && req.body.reason.trim()
        ? req.body.reason.trim()
        : "Declined by admin";
    await refundWithdrawal({
      userId: Number(row.user_id),
      amount: Number(row.amount),
      reference: String(row.reference),
      id: row.id,
      reason,
    });
    void notifyWithdrawal({
      userId: Number(row.user_id),
      netAmount: Number(row.net_amount),
      phone: String(row.phone),
      reference: String(row.reference),
      status: "failed",
      error: reason,
    }).catch((e) => console.warn("FCM withdrawal reject notify:", e));
    res.json({ ok: true, status: "rejected" });
  },
);
