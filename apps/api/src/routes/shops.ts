import { Router } from "express";
import { query } from "../db/pool.js";
import { requireAuth } from "../middleware/auth.js";

export const shopsRouter = Router();

function mapShop(row: Record<string, unknown>) {
  return {
    id: Number(row.id) || 0,
    sellerId: Number(row.seller_id) || 0,
    name: String(row.name ?? ""),
    logo: row.logo?.toString(),
    description: row.description?.toString(),
    phone: row.phone?.toString(),
    email: row.email?.toString(),
    isActive: row.is_active !== false,
    city: row.city?.toString(),
    address: row.address?.toString(),
    latitude: row.latitude != null ? Number(row.latitude) : undefined,
    longitude: row.longitude != null ? Number(row.longitude) : undefined,
  };
}

shopsRouter.get("/", requireAuth, async (_req, res) => {
  const result = await query(`SELECT * FROM shops ORDER BY name ASC`);
  res.json(result.rows.map((r) => mapShop(r)));
});

shopsRouter.get("/:id", requireAuth, async (req, res) => {
  const result = await query(`SELECT * FROM shops WHERE id = $1`, [req.params.id]);
  if (!result.rows[0]) {
    res.status(404).json({ error: "Shop not found" });
    return;
  }
  res.json(mapShop(result.rows[0]));
});

shopsRouter.post("/", requireAuth, async (req, res) => {
  if (req.user!.role !== "admin" && req.user!.role !== "seller") {
    res.status(403).json({ error: "Forbidden" });
    return;
  }
  const body = req.body as Record<string, unknown>;
  const name = String(body.name ?? "").trim();
  if (!name) {
    res.status(400).json({ error: "name is required" });
    return;
  }
  const sellerId =
    req.user!.role === "admin" && body.seller_id != null
      ? Number(body.seller_id)
      : req.user!.id;
  if (!sellerId) {
    res.status(400).json({ error: "seller_id is required" });
    return;
  }
  const result = await query(
    `INSERT INTO shops (
       seller_id, name, logo, description, phone, email, is_active,
       city, address, latitude, longitude
     ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)
     RETURNING *`,
    [
      sellerId,
      name,
      body.logo ?? null,
      body.description ?? null,
      body.phone ?? null,
      body.email ?? null,
      body.is_active !== false,
      body.city ?? null,
      body.address ?? null,
      body.latitude ?? null,
      body.longitude ?? null,
    ],
  );
  res.status(201).json(mapShop(result.rows[0]));
});

shopsRouter.patch("/:id", requireAuth, async (req, res) => {
  const role = req.user!.role;
  const shopId = Number(req.params.id);

  if (role !== "admin") {
    if (role !== "seller") {
      res.status(403).json({ error: "Forbidden" });
      return;
    }
    const shop = await query(`SELECT seller_id FROM shops WHERE id = $1`, [shopId]);
    const sellerId = Number(shop.rows[0]?.seller_id);
    if (req.user!.id !== sellerId) {
      res.status(403).json({ error: "Forbidden" });
      return;
    }
  }
  const allowed = [
    "name",
    "logo",
    "description",
    "phone",
    "email",
    "is_active",
    "city",
    "address",
    "latitude",
    "longitude",
    ...(role === "admin" ? (["seller_id"] as const) : []),
  ] as const;
  const body = req.body as Record<string, unknown>;
  const sets: string[] = [];
  const values: unknown[] = [];
  let idx = 1;
  for (const key of allowed) {
    if (body[key] !== undefined) {
      sets.push(`${key} = $${idx++}`);
      values.push(body[key]);
    }
  }
  if (!sets.length) {
    res.status(400).json({ error: "No fields to update" });
    return;
  }
  sets.push("updated_at = NOW()");
  values.push(shopId);
  const result = await query(
    `UPDATE shops SET ${sets.join(", ")} WHERE id = $${idx} RETURNING *`,
    values,
  );
  if (!result.rows[0]) {
    res.status(404).json({ error: "Shop not found" });
    return;
  }
  res.json(mapShop(result.rows[0]));
});

shopsRouter.delete("/:id", requireAuth, async (req, res) => {
  if (req.user!.role !== "admin") {
    res.status(403).json({ error: "Forbidden" });
    return;
  }
  const shopId = Number(req.params.id);
  await query(`DELETE FROM products WHERE shop_id = $1`, [shopId]);
  const result = await query(`DELETE FROM shops WHERE id = $1 RETURNING id`, [shopId]);
  if (!result.rows[0]) {
    res.status(404).json({ error: "Shop not found" });
    return;
  }
  res.json({ ok: true, id: shopId });
});
