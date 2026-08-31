import { Router } from "express";
import { admin, initFirebaseAdmin } from "../firebase-admin.js";
import { query } from "../db/pool.js";
import { requireAuth } from "../middleware/auth.js";

export const productsRouter = Router();

function mapProduct(row: Record<string, unknown>) {
  return {
    id: String(row.id),
    syncId: row.sync_id?.toString(),
    shopId: Number(row.shop_id) || 0,
    categoryId: Number(row.category_id) || 0,
    name: String(row.name ?? ""),
    description: row.description?.toString(),
    price: Number(row.price) || 0,
    discountPrice: row.discount_price != null ? Number(row.discount_price) : undefined,
    image: row.image?.toString(),
    stockQuantity: Number(row.stock_quantity) || 0,
    isPromoted: Boolean(row.is_promoted),
    isFlashSale: Boolean(row.is_flash_sale),
    shopName: row.shop_name?.toString(),
    categoryName: row.category_name?.toString(),
  };
}

productsRouter.get("/", requireAuth, async (_req, res) => {
  const result = await query(
    `SELECT * FROM products ORDER BY updated_at DESC`,
  );
  res.json(result.rows.map((r) => mapProduct(r)));
});

productsRouter.get("/:id", requireAuth, async (req, res) => {
  const result = await query(`SELECT * FROM products WHERE id = $1`, [req.params.id]);
  if (!result.rows[0]) {
    res.status(404).json({ error: "Product not found" });
    return;
  }
  res.json(mapProduct(result.rows[0]));
});

productsRouter.patch("/:id", requireAuth, async (req, res) => {
  const role = req.user!.role;
  if (role !== "seller" && role !== "admin") {
    res.status(403).json({ error: "Forbidden" });
    return;
  }
  const allowed = [
    "name",
    "description",
    "price",
    "discount_price",
    "image",
    "stock_quantity",
    "is_promoted",
    "is_flash_sale",
    "category_id",
    "category_name",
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
  values.push(req.params.id);
  const result = await query(
    `UPDATE products SET ${sets.join(", ")} WHERE id = $${idx} RETURNING *`,
    values,
  );
  if (!result.rows[0]) {
    res.status(404).json({ error: "Product not found" });
    return;
  }
  res.json(mapProduct(result.rows[0]));
});

productsRouter.delete("/:id", requireAuth, async (req, res) => {
  const role = req.user!.role;
  if (role !== "seller" && role !== "admin") {
    res.status(403).json({ error: "Forbidden" });
    return;
  }
  const id = String(req.params.id ?? "").trim();
  if (!id) {
    res.status(400).json({ error: "Product id is required" });
    return;
  }

  try {
    await query(`DELETE FROM products WHERE id = $1 OR sync_id = $1`, [id]);
  } catch {
    // Catalog lives in Firestore; local sqlite may not have a products table.
  }

  try {
    initFirebaseAdmin();
    await admin.firestore().collection("products").doc(id).delete();
  } catch (err) {
    console.warn("Firestore product delete failed:", err);
  }

  res.json({ ok: true, id });
});
