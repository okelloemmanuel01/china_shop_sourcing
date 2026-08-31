import "dotenv/config";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import admin from "firebase-admin";
import pg from "pg";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

function hashUid(uid: string): number {
  let hash = 2166136261;
  for (let i = 0; i < uid.length; i += 1) {
    hash ^= uid.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return (hash >>> 0) || 1;
}

function parseNum(v: unknown): number | undefined {
  if (v == null) return undefined;
  if (typeof v === "number" && Number.isFinite(v)) return v;
  const n = Number(v);
  return Number.isFinite(n) ? n : undefined;
}

function parseBool(v: unknown): boolean {
  if (typeof v === "boolean") return v;
  if (typeof v === "number") return v === 1;
  const s = String(v ?? "").toLowerCase();
  return s === "1" || s === "true";
}

function initFirebase() {
  const projectId = process.env.FIREBASE_PROJECT_ID;
  const clientEmail = process.env.FIREBASE_CLIENT_EMAIL;
  const privateKey = process.env.FIREBASE_PRIVATE_KEY?.replace(/\\n/g, "\n");
  if (projectId && clientEmail && privateKey) {
    admin.initializeApp({
      credential: admin.credential.cert({ projectId, clientEmail, privateKey }),
    });
  } else {
    admin.initializeApp();
  }
  return admin.firestore();
}

async function main() {
  const dbUrl = process.env.DATABASE_URL;
  if (!dbUrl) throw new Error("DATABASE_URL is required");

  const schemaPath = path.join(__dirname, "../apps/api/src/db/schema.sql");
  const pool = new pg.Pool({
    connectionString: dbUrl,
    ssl: dbUrl.includes("localhost") ? undefined : { rejectUnauthorized: false },
  });

  console.log("Applying schema...");
  const schema = fs.readFileSync(schemaPath, "utf8");
  await pool.query(schema);

  console.log("Connecting to Firestore...");
  const firestore = initFirebase();

  const usersSnap = await firestore.collection("users").get();
  console.log(`Migrating ${usersSnap.size} users...`);
  for (const doc of usersSnap.docs) {
    const data = doc.data();
    const firebaseUid = doc.id;
    const id = parseNum(data.id) ?? hashUid(firebaseUid);
    await pool.query(
      `INSERT INTO users (id, firebase_uid, name, email, phone, role, created_at, updated_at)
       VALUES ($1,$2,$3,$4,$5,$6,COALESCE($7::timestamptz, NOW()), NOW())
       ON CONFLICT (firebase_uid) DO UPDATE SET
         name = EXCLUDED.name,
         email = EXCLUDED.email,
         phone = EXCLUDED.phone,
         role = EXCLUDED.role,
         updated_at = NOW()`,
      [
        id,
        firebaseUid,
        String(data.name ?? ""),
        String(data.email ?? ""),
        data.phone?.toString() ?? null,
        String(data.role ?? "user"),
        data.created_at?.toDate?.()?.toISOString?.() ?? data.created_at ?? null,
      ],
    );
  }

  const shopsSnap = await firestore.collection("shops").get();
  console.log(`Migrating ${shopsSnap.size} shops...`);
  for (const doc of shopsSnap.docs) {
    const data = doc.data();
    const id = parseNum(data.id) ?? parseNum(doc.id) ?? undefined;
    if (id == null) continue;
    await pool.query(
      `INSERT INTO shops (id, seller_id, name, logo, description, phone, email, is_active, city, address, latitude, longitude, updated_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,NOW())
       ON CONFLICT (id) DO UPDATE SET
         seller_id = EXCLUDED.seller_id,
         name = EXCLUDED.name,
         logo = EXCLUDED.logo,
         description = EXCLUDED.description,
         phone = EXCLUDED.phone,
         email = EXCLUDED.email,
         is_active = EXCLUDED.is_active,
         city = EXCLUDED.city,
         address = EXCLUDED.address,
         latitude = EXCLUDED.latitude,
         longitude = EXCLUDED.longitude,
         updated_at = NOW()`,
      [
        id,
        parseNum(data.seller_id) ?? 0,
        String(data.name ?? "Shop"),
        data.logo?.toString() ?? null,
        data.description?.toString() ?? null,
        data.phone?.toString() ?? null,
        data.email?.toString() ?? null,
        data.is_active != null ? parseBool(data.is_active) : true,
        data.city?.toString() ?? null,
        data.address?.toString() ?? null,
        parseNum(data.latitude) ?? null,
        parseNum(data.longitude) ?? null,
      ],
    );
  }

  const productsSnap = await firestore.collection("products").get();
  console.log(`Migrating ${productsSnap.size} products...`);
  for (const doc of productsSnap.docs) {
    const data = doc.data();
    await pool.query(
      `INSERT INTO products (
        id, sync_id, shop_id, category_id, name, description, price, discount_price,
        image, stock_quantity, is_promoted, is_flash_sale, shop_name, category_name, updated_at
      ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,NOW())
      ON CONFLICT (id) DO UPDATE SET
        sync_id = EXCLUDED.sync_id,
        shop_id = EXCLUDED.shop_id,
        category_id = EXCLUDED.category_id,
        name = EXCLUDED.name,
        description = EXCLUDED.description,
        price = EXCLUDED.price,
        discount_price = EXCLUDED.discount_price,
        image = EXCLUDED.image,
        stock_quantity = EXCLUDED.stock_quantity,
        is_promoted = EXCLUDED.is_promoted,
        is_flash_sale = EXCLUDED.is_flash_sale,
        shop_name = EXCLUDED.shop_name,
        category_name = EXCLUDED.category_name,
        updated_at = NOW()`,
      [
        doc.id,
        data.sync_id?.toString() ?? null,
        parseNum(data.shop_id) ?? 0,
        parseNum(data.category_id) ?? 0,
        String(data.name ?? ""),
        data.description?.toString() ?? null,
        parseNum(data.price) ?? 0,
        parseNum(data.discount_price) ?? null,
        data.image?.toString() ?? null,
        parseNum(data.stock_quantity) ?? 0,
        parseBool(data.is_promoted),
        data.is_flash_sale != null ? parseBool(data.is_flash_sale) : false,
        data.shop_name?.toString() ?? null,
        data.category_name?.toString() ?? null,
      ],
    );
  }

  const ordersSnap = await firestore.collection("orders").get();
  console.log(`Migrating ${ordersSnap.size} orders...`);
  for (const doc of ordersSnap.docs) {
    const data = doc.data();
    const orderId = parseNum(data.id) ?? parseNum(doc.id);
    if (orderId == null) continue;

    await pool.query(
      `INSERT INTO orders (
        id, user_id, shop_id, shop_name, seller_ids, total_amount, product_total,
        transport_fee, admin_commission, seller_amount, delivery_address, delivery_area,
        delivery_notes, delivery_latitude, delivery_longitude, phone, customer_name,
        payment_method, payment_status, payment_transaction_id, order_tracking_id,
        order_status, delivery_guy_id, source, created_at, updated_at
      ) VALUES (
        $1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20,$21,$22,$23,$24,COALESCE($25::timestamptz, NOW()), NOW()
      )
      ON CONFLICT (id) DO UPDATE SET
        order_status = EXCLUDED.order_status,
        payment_status = EXCLUDED.payment_status,
        updated_at = NOW()`,
      [
        orderId,
        parseNum(data.user_id) ?? 0,
        parseNum(data.shop_id) ?? null,
        data.shop_name?.toString() ?? null,
        Array.isArray(data.seller_ids)
          ? data.seller_ids.map((v) => parseNum(v) ?? 0)
          : [],
        parseNum(data.total_amount) ?? 0,
        parseNum(data.product_total) ?? 0,
        parseNum(data.transport_fee) ?? 0,
        parseNum(data.admin_commission) ?? 0,
        parseNum(data.seller_amount) ?? 0,
        String(data.delivery_address ?? ""),
        data.delivery_area?.toString() ?? null,
        data.delivery_notes?.toString() ?? null,
        parseNum(data.delivery_latitude) ?? null,
        parseNum(data.delivery_longitude) ?? null,
        data.phone?.toString() ?? data.user_phone?.toString() ?? null,
        (data.customer_name ?? data.user_name)?.toString() ?? null,
        String(data.payment_method ?? "cash_on_delivery"),
        String(data.payment_status ?? "pending"),
        data.payment_transaction_id?.toString() ?? null,
        data.order_tracking_id?.toString() ?? null,
        String(data.order_status ?? data.status ?? "pending"),
        parseNum(data.delivery_guy_id) ?? null,
        data.source?.toString() ?? "firestore",
        data.created_at?.toDate?.()?.toISOString?.() ?? data.created_at ?? null,
      ],
    );

    await pool.query(`DELETE FROM order_items WHERE order_id = $1`, [orderId]);
    const items = Array.isArray(data.items) ? data.items : [];
    for (const item of items) {
      await pool.query(
        `INSERT INTO order_items (order_id, product_id, product_name, product_image, shop_id, shop_name, quantity, price)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
        [
          orderId,
          String(item.product_id ?? item.productId ?? ""),
          String(item.product_name ?? item.productName ?? "Item"),
          (item.image ?? item.product_image)?.toString() ?? null,
          parseNum(item.shop_id ?? item.shopId) ?? 0,
          item.shop_name?.toString() ?? null,
          parseNum(item.quantity) ?? 1,
          parseNum(item.price) ?? 0,
        ],
      );
    }
  }

  console.log("Migration complete.");
  await pool.end();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
