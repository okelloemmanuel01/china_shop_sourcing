import { Router } from "express";
import { query } from "../db/pool.js";
import { requireAuth, requireRole } from "../middleware/auth.js";

export const usersRouter = Router();

usersRouter.get("/", requireAuth, requireRole("admin"), async (_req, res) => {
  const result = await query(
    `SELECT id, firebase_uid, name, email, phone, role FROM users ORDER BY created_at DESC LIMIT 500`,
  );
  res.json(
    result.rows.map((row) => ({
      id: row.id,
      uid: row.firebase_uid,
      name: row.name,
      email: row.email,
      phone: row.phone,
      role: row.role,
    })),
  );
});

usersRouter.get("/me", requireAuth, async (req, res) => {
  res.json({
    id: req.user!.id,
    uid: req.user!.firebaseUid,
    name: req.user!.name,
    email: req.user!.email,
    phone: req.user!.phone ?? null,
    role: req.user!.role,
  });
});

usersRouter.patch("/me", requireAuth, async (req, res) => {
  const { phone, fcm_token, name, role } = req.body as {
    phone?: string;
    fcm_token?: string;
    name?: string;
    role?: "user" | "seller" | "admin";
  };
  const fields: string[] = [];
  const values: unknown[] = [];
  let idx = 1;

  if (phone !== undefined) {
    fields.push(`phone = $${idx++}`);
    values.push(phone);
  }
  if (fcm_token !== undefined) {
    fields.push(`fcm_token = $${idx++}`);
    values.push(fcm_token);
  }
  if (name !== undefined) {
    fields.push(`name = $${idx++}`);
    values.push(name);
  }
  if (role !== undefined) {
    const email = (req.user!.email || "").toLowerCase();
    const adminAllowlist = (process.env.ADMIN_EMAILS || "")
      .split(",")
      .map((e) => e.trim().toLowerCase())
      .filter(Boolean);
    const allowed =
      role === "user" ||
      role === "seller" ||
      (role === "admin" && adminAllowlist.includes(email));
    if (!allowed) {
      res.status(403).json({ error: "Cannot set that role for this account" });
      return;
    }
    fields.push(`role = $${idx++}`);
    values.push(role);
  }
  fields.push(`updated_at = NOW()`);

  if (values.length === 0) {
    res.status(400).json({ error: "No fields to update" });
    return;
  }

  values.push(req.user!.firebaseUid);
  const result = await query(
    `UPDATE users SET ${fields.join(", ")} WHERE firebase_uid = $${idx}
     RETURNING id, firebase_uid, name, email, phone, role`,
    values,
  );
  const row = result.rows[0];
  req.user = {
    id: row.id,
    firebaseUid: row.firebase_uid,
    name: row.name,
    email: row.email,
    phone: row.phone ?? undefined,
    role: row.role,
  };
  res.json({
    id: row.id,
    uid: row.firebase_uid,
    name: row.name,
    email: row.email,
    phone: row.phone,
    role: row.role,
  });
});
