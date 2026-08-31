import { Router } from "express";
import { query } from "../db/pool.js";
import { requireAuth } from "../middleware/auth.js";
import { listAdminIds } from "../services/notifications.js";

export const walletsRouter = Router();

async function walletOwnerId(userId: number, role: string): Promise<number> {
  if (role !== "admin") return userId;
  const ids = await listAdminIds();
  return ids[0] ?? userId;
}

walletsRouter.get("/me", requireAuth, async (req, res) => {
  const ownerId = await walletOwnerId(req.user!.id, req.user!.role);
  await query(
    `INSERT INTO wallets (user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING`,
    [ownerId],
  );
  const result = await query(`SELECT * FROM wallets WHERE user_id = $1`, [ownerId]);
  const row = result.rows[0];
  res.json({
    userId: ownerId,
    balance: Number(row?.balance ?? 0),
    totalEarned: Number(row?.total_earned ?? 0),
    totalWithdrawn: Number(row?.total_withdrawn ?? 0),
  });
});

walletsRouter.get("/me/transactions", requireAuth, async (req, res) => {
  const ownerId = await walletOwnerId(req.user!.id, req.user!.role);
  const result = await query(
    `SELECT id, order_id, type, amount, status, reference, created_at
     FROM wallet_transactions WHERE user_id = $1 ORDER BY created_at DESC LIMIT 100`,
    [ownerId],
  );
  res.json(
    result.rows.map((row) => ({
      id: row.id,
      orderId: row.order_id != null ? String(row.order_id) : null,
      type: row.type,
      amount: Number(row.amount),
      status: row.status,
      reference: row.reference,
      createdAt: row.created_at instanceof Date ? row.created_at.toISOString() : row.created_at,
    })),
  );
});
