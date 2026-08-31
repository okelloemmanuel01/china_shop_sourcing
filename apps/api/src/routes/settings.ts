import { Router } from "express";
import { query } from "../db/pool.js";
import { requireAuth, requireRole } from "../middleware/auth.js";
import { WITHDRAWAL_FEE_TIERS } from "../services/money.js";

export const settingsRouter = Router();

const KEYS = ["withdrawal_fee", "min_withdrawal", "min_withdrawal_user"] as const;

const DEFAULTS: Record<(typeof KEYS)[number], string> = {
  withdrawal_fee: "500",
  min_withdrawal: "5000",
  min_withdrawal_user: "15000",
};

async function readSettings() {
  const result = await query<{ key: string; value: string }>(
    `SELECT key, value FROM app_settings WHERE key = ANY($1)`,
    [KEYS as unknown as string[]],
  );
  const map = new Map(result.rows.map((r) => [r.key, r.value]));
  return {
    withdrawalFeeTiers: WITHDRAWAL_FEE_TIERS,
    minWithdrawal: Number(map.get("min_withdrawal") ?? DEFAULTS.min_withdrawal),
    minWithdrawalUser: Number(
      map.get("min_withdrawal_user") ?? DEFAULTS.min_withdrawal_user,
    ),
  };
}

settingsRouter.get("/", requireAuth, async (_req, res) => {
  res.json(await readSettings());
});

settingsRouter.patch("/", requireAuth, requireRole("admin"), async (req, res) => {
  const body = req.body as Record<string, unknown>;
  const updates: Array<[string, string]> = [];
  if (body.withdrawal_fee != null) {
    updates.push(["withdrawal_fee", String(Number(body.withdrawal_fee) || 0)]);
  }
  if (body.min_withdrawal != null) {
    updates.push(["min_withdrawal", String(Number(body.min_withdrawal) || 0)]);
  }
  if (body.min_withdrawal_user != null) {
    updates.push([
      "min_withdrawal_user",
      String(Number(body.min_withdrawal_user) || 0),
    ]);
  }
  if (!updates.length) {
    res.status(400).json({ error: "No settings to update" });
    return;
  }
  for (const [key, value] of updates) {
    await query(
      `INSERT INTO app_settings (key, value, updated_at)
       VALUES ($1, $2, NOW())
       ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = NOW()`,
      [key, value],
    );
  }
  res.json(await readSettings());
});
