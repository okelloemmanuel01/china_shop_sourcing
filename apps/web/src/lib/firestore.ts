"use client";

import type { Order, Product, Shop, UserRole } from "@pikup/shared";
import { hasDiscount, parseOrderUnit } from "@pikup/shared";
import { API_ROUTES, apiBaseUrl, apiFetch } from "./api";
import {
  deleteFirestoreDoc,
  getFirestoreDoc,
  listCollectionDocs,
  setFirestoreDoc,
} from "./firestoreClient";
import { normalizeBuyerId, orderBelongsToBuyer } from "./orderMatch";

const POLL_MS = 8000;
const PRODUCT_POLL_MS = 45000;
const CATALOG_CACHE_KEY = "css_catalog_v1";
const CATALOG_CACHE_MS = 5 * 60_000;

let memoryCatalog: Product[] | null = null;

function readCatalogCache(): Product[] | null {
  if (memoryCatalog?.length) return memoryCatalog;
  try {
    const raw = sessionStorage.getItem(CATALOG_CACHE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as { at?: number; products?: Product[] };
    if (
      Array.isArray(parsed.products) &&
      parsed.products.length &&
      typeof parsed.at === "number" &&
      Date.now() - parsed.at < CATALOG_CACHE_MS
    ) {
      memoryCatalog = parsed.products;
      return parsed.products;
    }
  } catch {
    /* ignore */
  }
  return null;
}

function writeCatalogCache(products: Product[]) {
  memoryCatalog = products;
  try {
    sessionStorage.setItem(
      CATALOG_CACHE_KEY,
      JSON.stringify({ at: Date.now(), products }),
    );
  } catch {
    /* quota / private mode */
  }
}

function withTimeout<T>(promise: Promise<T>, ms: number): Promise<T> {
  return new Promise((resolve, reject) => {
    const timer = window.setTimeout(() => reject(new Error("timeout")), ms);
    promise.then(
      (value) => {
        window.clearTimeout(timer);
        resolve(value);
      },
      (err) => {
        window.clearTimeout(timer);
        reject(err);
      },
    );
  });
}

function poll<T>(
  load: () => Promise<T>,
  cb: (data: T) => void,
  intervalMs = POLL_MS,
  onError?: (err: unknown) => void,
): () => void {
  let active = true;
  let inFlight = false;
  // Skip re-rendering the caller when a poll cycle returns data identical to
  // what was last shown — every 8s tick otherwise forced a fresh array
  // reference through React state, which is what made lists feel like they
  // kept "reloading" even though nothing had actually changed.
  let lastEmitted: string | undefined;
  const run = () => {
    if (!active || inFlight) return;
    if (typeof document !== "undefined" && document.visibilityState === "hidden") {
      return;
    }
    inFlight = true;
    load()
      .then((data) => {
        if (!active) return;
        const serialized = JSON.stringify(data);
        if (serialized === lastEmitted) return;
        lastEmitted = serialized;
        cb(data);
      })
      .catch((err) => {
        console.error(err);
        if (active) onError?.(err);
      })
      .finally(() => {
        inFlight = false;
      });
  };
  run();
  const timer = window.setInterval(run, intervalMs);
  const onVis = () => {
    if (document.visibilityState === "visible") run();
  };
  document.addEventListener("visibilitychange", onVis);
  return () => {
    active = false;
    window.clearInterval(timer);
    document.removeEventListener("visibilitychange", onVis);
  };
}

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

function mapShop(id: string, data: Record<string, unknown>): Shop {
  return {
    id: num(data.id, Number(id) || 0),
    sellerId: num(data.seller_id ?? data.sellerId),
    name: str(data.name, "Shop"),
    logo: data.logo != null ? str(data.logo) : undefined,
    description: data.description != null ? str(data.description) : undefined,
    phone: data.phone != null ? str(data.phone) : undefined,
    email: data.email != null ? str(data.email) : undefined,
    isActive: data.is_active == null && data.isActive == null
      ? true
      : bool(data.is_active ?? data.isActive),
    city: data.city != null ? str(data.city) : undefined,
    address: data.address != null ? str(data.address) : undefined,
    latitude: data.latitude != null ? num(data.latitude) : undefined,
    longitude: data.longitude != null ? num(data.longitude) : undefined,
  };
}

function mapOrder(id: string, data: Record<string, unknown>): Order {
  return {
    id: str(data.id, id),
    userId: num(data.user_id ?? data.userId),
    totalAmount: num(data.total_amount ?? data.totalAmount),
    status: str(data.order_status ?? data.status, "pending"),
    deliveryAddress: str(data.delivery_address ?? data.deliveryAddress, "—"),
    deliveryArea: str(data.delivery_area ?? data.deliveryArea),
    createdAt: str(data.created_at ?? data.createdAt, new Date().toISOString()),
    shopId: data.shop_id != null || data.shopId != null
      ? num(data.shop_id ?? data.shopId)
      : undefined,
    shopName: data.shop_name != null || data.shopName != null
      ? str(data.shop_name ?? data.shopName)
      : undefined,
    transportFee: data.transport_fee != null ? num(data.transport_fee) : undefined,
    deliveryFeeAmount:
      data.delivery_fee_amount != null ? num(data.delivery_fee_amount) : undefined,
    deliveryFeeStatus:
      data.delivery_fee_status != null ? str(data.delivery_fee_status) : undefined,
    courierName: data.courier_name != null ? str(data.courier_name) : undefined,
    courierPhone: data.courier_phone != null ? str(data.courier_phone) : undefined,
    courierNotes: data.courier_notes != null ? str(data.courier_notes) : undefined,
    phone: data.phone != null ? str(data.phone) : undefined,
    customerName: data.customer_name != null ? str(data.customer_name) : undefined,
    paymentMethod: data.payment_method != null ? str(data.payment_method) : undefined,
    paymentStatus: data.payment_status != null ? str(data.payment_status) : undefined,
  };
}

function mapProduct(id: string, data: Record<string, unknown>): Product {
  // Always use the Firestore document id for reads/writes (mobile sync_id UUID).
  // data.id is often a device-local SQLite id and must not be used as the doc key.
  return {
    id,
    syncId: data.sync_id != null ? str(data.sync_id) : undefined,
    shopId: num(data.shop_id ?? data.shopId),
    categoryId: num(data.category_id ?? data.categoryId),
    name: str(data.name, "Product"),
    description: data.description != null ? str(data.description) : undefined,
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
    orderUnit: parseOrderUnit(data.order_unit ?? data.orderUnit),
    orderQuantity:
      data.order_quantity != null || data.orderQuantity != null
        ? num(data.order_quantity ?? data.orderQuantity)
        : undefined,
  };
}

async function fromFirestoreProducts(): Promise<Product[]> {
  const rows = await listCollectionDocs("products");
  return rows.map(({ id, data }) => mapProduct(id, data));
}

async function fromFirestoreShops(): Promise<Shop[]> {
  const rows = await listCollectionDocs("shops");
  return rows.map(({ id, data }) => mapShop(id, data));
}

async function fromFirestoreOrders(): Promise<Order[]> {
  const rows = await listCollectionDocs("orders");
  return rows
    .map(({ id, data }) => mapOrder(id, data))
    .sort(
      (a, b) => new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime(),
    );
}

async function fromFirestoreUsers() {
  try {
    const rows = await listCollectionDocs("users");
    return rows.map(({ id, data }) => ({
      id: Number(data.id) || 0,
      uid: str(data.uid, id),
      name: str(data.name, "User"),
      email: str(data.email),
      role: str(data.role, "user"),
    }));
  } catch (err) {
    // users/{uid} rules may block full collection reads — show signed-in profile at least.
    console.warn("Firestore users list failed:", err);
    const { getFirebaseAuth } = await import("./firebase");
    const user = getFirebaseAuth().currentUser;
    if (!user) return [];
    return [
      {
        id: 0,
        uid: user.uid,
        name: user.displayName ?? user.email?.split("@")[0] ?? "Admin",
        email: user.email ?? "",
        role: "admin",
      },
    ];
  }
}

export async function fetchProducts(
  opts?: { preferFirestore?: boolean },
): Promise<Product[]> {
  const cached = readCatalogCache();

  const tryCatalog = async () => {
    const rows = await fromPublicCatalog();
    return rows.length ? rows : null;
  };

  const tryFirestore = async () => {
    const rows = await withTimeout(fromFirestoreProducts(), 4000);
    return rows.length ? rows : null;
  };

  const first = opts?.preferFirestore
    ? await firstNonEmpty([tryFirestore(), tryCatalog()])
    : await firstNonEmpty([tryCatalog(), tryFirestore()]);

  if (first?.length) {
    writeCatalogCache(first);
    return first;
  }
  return cached ?? [];
}

function firstNonEmpty(
  tasks: Array<Promise<Product[] | null>>,
): Promise<Product[] | null> {
  return new Promise((resolve) => {
    let pending = tasks.length;
    let done = false;
    for (const task of tasks) {
      task
        .then((rows) => {
          if (!done && rows?.length) {
            done = true;
            resolve(rows);
          }
        })
        .catch(() => undefined)
        .finally(() => {
          pending -= 1;
          if (!done && pending === 0) resolve(null);
        });
    }
  });
}

async function fromPublicCatalog(): Promise<Product[]> {
  const base = apiBaseUrl();
  if (!base) return [];
  const controller = new AbortController();
  const timeout = window.setTimeout(() => controller.abort(), 2500);
  try {
    const res = await fetch(`${base}${API_ROUTES.catalogProducts}`, {
      signal: controller.signal,
      headers: { Accept: "application/json" },
    });
    if (!res.ok) return [];
    const body = (await res.json()) as Product[];
    return Array.isArray(body) ? body : [];
  } catch (err) {
    console.warn("Public catalog failed:", err);
    return [];
  } finally {
    window.clearTimeout(timeout);
  }
}

export function subscribeProducts(
  cb: (products: Product[]) => void,
  opts?: { preferFirestore?: boolean },
): () => void {
  const cached = readCatalogCache();
  if (cached?.length) cb(cached);
  return poll(
    () => fetchProducts(opts),
    cb,
    opts?.preferFirestore ? 15000 : PRODUCT_POLL_MS,
  );
}

export async function fetchProduct(id: string): Promise<Product | null> {
  const cached = readCatalogCache()?.find((p) => p.id === id || p.syncId === id);
  if (cached) return cached;

  try {
    const data = await withTimeout(getFirestoreDoc("products", id), 4000);
    if (data) return mapProduct(id, data);
  } catch {
    /* fall through */
  }

  const base = apiBaseUrl();
  if (base) {
    const controller = new AbortController();
    const timeout = window.setTimeout(() => controller.abort(), 2500);
    try {
      const res = await fetch(`${base}${API_ROUTES.catalogProduct(id)}`, {
        signal: controller.signal,
        headers: { Accept: "application/json" },
      });
      if (res.ok) {
        const body = (await res.json()) as Product;
        if (body?.id) return body;
      }
    } catch {
      /* fall through */
    } finally {
      window.clearTimeout(timeout);
    }
  }

  try {
    return await apiFetch<Product>(API_ROUTES.product(id));
  } catch {
    return null;
  }
}

export async function fetchShops(): Promise<Shop[]> {
  try {
    return await fromFirestoreShops();
  } catch (err) {
    console.warn("Firestore shops failed, trying API:", err);
    return apiFetch<Shop[]>(API_ROUTES.shops);
  }
}

export function subscribeShops(cb: (shops: Shop[]) => void): () => void {
  return poll(
    () => fetchShops().catch(() => []),
    cb,
  );
}

export function subscribeOrders(
  filter: {
    userId?: number;
    shopId?: number;
    phone?: string;
    scope?: "buyer" | "seller";
  },
  cb: (orders: Order[]) => void,
  onError?: (message: string) => void,
): () => void {
  return poll(
    async () => {
      const params = new URLSearchParams();
      if (filter.scope) params.set("scope", filter.scope);
      if (filter.phone?.trim()) params.set("phone", filter.phone.trim());
      const qs = params.toString();
      const path = qs ? `${API_ROUTES.orders}?${qs}` : API_ROUTES.orders;

      let orders: Order[];
      const useApi = Boolean(apiBaseUrl());
      if (useApi) {
        orders = await apiFetch<Order[]>(path);
      } else {
        orders = await fromFirestoreOrders();
        const buyerId = normalizeBuyerId(filter.userId);
        const phone = filter.phone?.trim();
        if (buyerId > 0 || phone) {
          orders = orders.filter((o) =>
            orderBelongsToBuyer(o, { userId: buyerId || undefined, phone }),
          );
        }
      }

      if (filter.shopId != null) {
        orders = orders.filter(
          (o) =>
            o.shopId === filter.shopId ||
            o.items?.some((item) => item.shopId === filter.shopId),
        );
      }
      orders.sort(
        (a, b) =>
          new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime(),
      );
      return orders;
    },
    cb,
    POLL_MS,
    (err) => {
      onError?.(err instanceof Error ? err.message : String(err));
    },
  );
}

export async function getUserProfile(uid: string) {
  const me = await apiFetch<{
    id: number;
    uid: string;
    name: string;
    email: string;
    phone?: string | null;
    role: UserRole;
  }>(API_ROUTES.usersMe);
  if (me.uid !== uid) return null;
  return {
    id: me.id,
    uid: me.uid,
    name: me.name,
    email: me.email,
    phone: me.phone ?? undefined,
    role: me.role,
  };
}

export async function upsertUserProfile(
  _uid: string,
  data: Record<string, unknown>,
) {
  const patch: Record<string, unknown> = {};
  if (data.name != null) patch.name = data.name;
  if (data.phone != null) patch.phone = data.phone;
  if (data.fcm_token != null) patch.fcm_token = data.fcm_token;
  if (Object.keys(patch).length === 0) return;
  await apiFetch(API_ROUTES.usersMe, {
    method: "PATCH",
    body: JSON.stringify(patch),
  });
}

export async function updateProductFields(
  productId: string,
  fields: Record<string, unknown>,
) {
  const payload: Record<string, unknown> = {
    updated_at: new Date().toISOString(),
  };
  if (fields.discount_price !== undefined) {
    payload.discount_price =
      fields.discount_price == null || fields.discount_price === ""
        ? null
        : Number(fields.discount_price);
  }
  if (fields.is_flash_sale !== undefined) {
    // Store boolean so mobile + web both read it via bool()
    payload.is_flash_sale =
      fields.is_flash_sale === true ||
      fields.is_flash_sale === 1 ||
      fields.is_flash_sale === "1";
  }
  for (const [key, value] of Object.entries(fields)) {
    if (key === "discount_price" || key === "is_flash_sale") continue;
    payload[key] = value;
  }

  // Catalog lives in Firestore (not Postgres). Write there first.
  await setFirestoreDoc("products", productId, payload);

  // Best-effort mirror to API when Postgres is available.
  try {
    await apiFetch(API_ROUTES.product(productId), {
      method: "PATCH",
      body: JSON.stringify({
        ...fields,
        is_flash_sale: payload.is_flash_sale,
        discount_price: payload.discount_price,
      }),
    });
  } catch {
    // API optional for catalog edits.
  }
}

export const PRODUCT_CATEGORIES = [
  "Electronics",
  "Fashion",
  "Books",
  "Food & Beverages",
  "Wines & Spirits",
  "Health & Beauty",
  "Sports",
  "Home & Garden",
  "Stationery",
] as const;

export type CreateProductInput = {
  shopId: number;
  shopName: string;
  name: string;
  description?: string;
  price: number;
  discountPrice?: number;
  isFlashSale?: boolean;
  categoryName: string;
  stockQuantity?: number;
  image?: string;
  orderUnit?: "moq" | "carton" | "dozen";
  orderQuantity?: number;
};

/** Create a catalog product in Firestore (doc id = sync_id), same shape as mobile. */
export async function createProduct(
  input: CreateProductInput,
): Promise<Product> {
  const syncId =
    typeof crypto !== "undefined" && "randomUUID" in crypto
      ? crypto.randomUUID()
      : `web_${Date.now()}_${Math.random().toString(36).slice(2, 10)}`;

  const categoryIndex = PRODUCT_CATEGORIES.indexOf(
    input.categoryName as (typeof PRODUCT_CATEGORIES)[number],
  );
  const categoryId = categoryIndex >= 0 ? categoryIndex + 1 : 1;
  const now = new Date().toISOString();
  const discountPrice =
    input.discountPrice != null &&
    Number.isFinite(input.discountPrice) &&
    input.discountPrice > 0
      ? input.discountPrice
      : null;
  const isFlashSale = Boolean(input.isFlashSale && discountPrice != null);

  const payload: Record<string, unknown> = {
    sync_id: syncId,
    shop_id: input.shopId,
    shop_name: input.shopName,
    category_id: categoryId,
    category_name: input.categoryName,
    name: input.name.trim(),
    description: input.description?.trim() || "",
    price: input.price,
    discount_price: discountPrice,
    is_flash_sale: isFlashSale,
    is_promoted: false,
    stock_quantity: input.stockQuantity ?? 0,
    image: input.image?.trim() || null,
    created_at: now,
    updated_at: now,
  };
  if (input.orderUnit && input.orderQuantity != null && input.orderQuantity > 0) {
    payload.order_unit = input.orderUnit;
    payload.order_quantity = Math.floor(input.orderQuantity);
  }

  await setFirestoreDoc("products", syncId, payload, false);

  const created = mapProduct(syncId, payload);
  writeCatalogCache([
    created,
    ...(readCatalogCache() ?? []).filter((p) => p.id !== created.id),
  ]);
  return created;
}

export async function deleteProduct(productId: string, syncId?: string) {
  const ids = [productId];
  if (syncId && syncId !== productId) ids.push(syncId);
  await Promise.all(ids.map((id) => deleteFirestoreDoc("products", id)));
  writeCatalogCache(
    (readCatalogCache() ?? []).filter(
      (p) => p.id !== productId && p.syncId !== productId && p.syncId !== syncId,
    ),
  );

  try {
    await apiFetch(API_ROUTES.product(productId), { method: "DELETE" });
  } catch {
    // API optional for catalog deletes.
  }
}

export async function updateOrderStatus(
  orderId: string,
  status: string,
  fields: Record<string, unknown> = {},
) {
  await apiFetch(API_ROUTES.orderStatus(orderId), {
    method: "PATCH",
    body: JSON.stringify({
      order_status: String(status),
      delivery_guy_id: fields.delivery_guy_id,
    }),
  });
}

export async function fetchAdminUsers() {
  try {
    return await apiFetch<
      Array<{ id: number; uid: string; name: string; email: string; role: string }>
    >(API_ROUTES.users);
  } catch {
    return fromFirestoreUsers();
  }
}

export function subscribeAdminUsers(
  cb: (
    users: Array<{ id: string; name: string; email: string; role: string }>,
  ) => void,
): () => void {
  return poll(async () => {
    const rows = await fetchAdminUsers();
    return rows.map((u) => ({
      id: u.uid || String(u.id),
      name: u.name,
      email: u.email,
      role: u.role,
    }));
  }, cb);
}

export async function quoteDeliveryFee(
  orderId: string,
  input: { amount: number; courier_name?: string; courier_phone?: string; courier_notes?: string },
) {
  return apiFetch(API_ROUTES.quoteDelivery(orderId), {
    method: "POST",
    body: JSON.stringify(input),
  });
}

export async function dispatchOrder(
  orderId: string,
  input: { courier_name?: string; courier_phone?: string; courier_notes?: string },
) {
  return apiFetch(API_ROUTES.dispatchOrder(orderId), {
    method: "POST",
    body: JSON.stringify(input),
  });
}

export async function confirmDelivered(orderId: string) {
  return apiFetch(API_ROUTES.confirmDelivered(orderId), { method: "POST" });
}

export async function fetchWallet() {
  return apiFetch<{ balance: number; totalEarned: number; totalWithdrawn: number }>(
    API_ROUTES.walletsMe,
  );
}

export async function cancelOrder(orderId: string) {
  return apiFetch(API_ROUTES.orderStatus(orderId), {
    method: "PATCH",
    body: JSON.stringify({ order_status: "cancelled" }),
  });
}

export function flashSaleProducts(products: Product[]): Product[] {
  return products.filter(
    (p) => p && p.isFlashSale && hasDiscount(p),
  );
}

export function productsByCategory(products: Product[]): Map<string, Product[]> {
  const map = new Map<string, Product[]>();
  for (const p of products) {
    const cat = p.categoryName?.trim() || "Other";
    if (!map.has(cat)) map.set(cat, []);
    map.get(cat)!.push(p);
  }
  return map;
}

export async function checkApiHealth(): Promise<boolean> {
  try {
    const base = apiBaseUrl();
    if (!base) return false;
    const res = await fetch(`${base}/health`, { cache: "no-store" });
    return res.ok;
  } catch {
    return false;
  }
}
