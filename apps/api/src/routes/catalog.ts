import { Router } from "express";
import { admin, initFirebaseAdmin } from "../firebase-admin.js";

export const catalogRouter = Router();

function num(v: unknown, fallback = 0): number {
  const n = Number(v);
  return Number.isFinite(n) ? n : fallback;
}

function str(v: unknown, fallback = ""): string {
  return v == null ? fallback : String(v);
}

function bool(v: unknown): boolean {
  return v === true || v === 1 || v === "1" || v === "true";
}

function orderUnit(v: unknown): "moq" | "carton" | "dozen" | undefined {
  const unit = String(v ?? "").trim().toLowerCase();
  if (unit === "moq" || unit === "carton" || unit === "dozen") return unit;
  return undefined;
}

function mapProduct(id: string, data: Record<string, unknown>, slim = false) {
  return {
    id,
    syncId: data.sync_id != null ? str(data.sync_id) : undefined,
    shopId: num(data.shop_id ?? data.shopId),
    categoryId: num(data.category_id ?? data.categoryId),
    name: str(data.name, "Product"),
    description: slim
      ? undefined
      : data.description != null
        ? str(data.description)
        : undefined,
    price: num(data.price),
    discountPrice:
      data.discount_price != null || data.discountPrice != null
        ? num(data.discount_price ?? data.discountPrice)
        : undefined,
    image: data.image != null ? str(data.image) : undefined,
    stockQuantity: num(data.stock_quantity ?? data.stockQuantity),
    isPromoted: bool(data.is_promoted ?? data.isPromoted),
    isFlashSale: bool(data.is_flash_sale ?? data.isFlashSale),
    shopName: data.shop_name != null ? str(data.shop_name) : undefined,
    categoryName: data.category_name != null ? str(data.category_name) : undefined,
    orderUnit: orderUnit(data.order_unit ?? data.orderUnit),
    orderQuantity:
      data.order_quantity != null || data.orderQuantity != null
        ? num(data.order_quantity ?? data.orderQuantity)
        : undefined,
  };
}

const CACHE_MS = 20_000;
let catalogCache: { at: number; body: ReturnType<typeof mapProduct>[] } | null =
  null;

function setCatalogHeaders(res: { setHeader: (k: string, v: string) => void }) {
  res.setHeader("Cache-Control", "public, max-age=20, stale-while-revalidate=60");
}

function hasFirestoreAdmin(): boolean {
  return Boolean(
    process.env.FIREBASE_PROJECT_ID &&
      process.env.FIREBASE_CLIENT_EMAIL &&
      process.env.FIREBASE_PRIVATE_KEY,
  );
}

/** Public catalog for guests. Uses Admin SDK so Firestore auth rules do not hide products. */
catalogRouter.get("/products", async (_req, res) => {
  try {
    if (catalogCache && Date.now() - catalogCache.at < CACHE_MS) {
      setCatalogHeaders(res);
      res.json(catalogCache.body);
      return;
    }
    if (!hasFirestoreAdmin()) {
      res.status(503).json({ error: "Catalog is temporarily unavailable." });
      return;
    }
    initFirebaseAdmin();
    const snap = await admin.firestore().collection("products").get();
    const products = snap.docs.map((d) =>
      mapProduct(d.id, d.data() as Record<string, unknown>, true),
    );
    catalogCache = { at: Date.now(), body: products };
    setCatalogHeaders(res);
    res.json(products);
  } catch (err) {
    console.warn("Public catalog failed:", err);
    res.status(503).json({ error: "Catalog is temporarily unavailable." });
  }
});

catalogRouter.get("/products/:id", async (req, res) => {
  try {
    if (!hasFirestoreAdmin()) {
      res.status(503).json({ error: "Catalog is temporarily unavailable." });
      return;
    }
    initFirebaseAdmin();
    const id = String(req.params.id ?? "").trim();
    if (!id) {
      res.status(400).json({ error: "Product id is required" });
      return;
    }
    const doc = await admin.firestore().collection("products").doc(id).get();
    if (doc.exists) {
      setCatalogHeaders(res);
      res.json(mapProduct(doc.id, doc.data() as Record<string, unknown>));
      return;
    }
    const listed = catalogCache?.body.find((p) => p.id === id || p.syncId === id);
    if (listed) {
      setCatalogHeaders(res);
      res.json(listed);
      return;
    }
    res.status(404).json({ error: "Product not found" });
  } catch (err) {
    console.warn("Public product failed:", err);
    res.status(503).json({ error: "Catalog is temporarily unavailable." });
  }
});
