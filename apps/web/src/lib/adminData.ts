"use client";

import type { Shop } from "@pikup/shared";
import { API_ROUTES, apiFetch } from "./api";
import {
  deleteFirestoreDoc,
  getFirestoreDoc,
  listCollectionDocs,
  setFirestoreDoc,
} from "./firestoreClient";

export type AppSettings = {
  withdrawalFeePercent: number;
  minWithdrawal: number;
  minWithdrawalUser: number;
};

export type WithdrawalRecord = {
  id: string;
  userId: number;
  amount: number;
  fee: number;
  netAmount: number;
  phone: string;
  status: string;
  reference?: string;
  createdAt: string;
  processedAt?: string;
  userName?: string;
  userEmail?: string;
  userRole?: string;
};

const DEFAULT_SETTINGS: AppSettings = {
  withdrawalFeePercent: 0,
  minWithdrawal: 5000,
  minWithdrawalUser: 15000,
};

function num(v: unknown, fallback = 0): number {
  const n = Number(v);
  return Number.isFinite(n) ? n : fallback;
}

function str(v: unknown, fallback = ""): string {
  return v == null ? fallback : String(v);
}

function shopToFirestore(shop: Partial<Shop> & { id: number }): Record<string, unknown> {
  const now = new Date().toISOString();
  return {
    id: shop.id,
    seller_id: shop.sellerId ?? 0,
    name: shop.name ?? "",
    logo: shop.logo ?? null,
    description: shop.description ?? null,
    phone: shop.phone ?? null,
    email: shop.email ?? null,
    is_active: shop.isActive ?? true,
    city: shop.city ?? null,
    address: shop.address ?? null,
    latitude: shop.latitude ?? null,
    longitude: shop.longitude ?? null,
    updated_at: now,
    created_at: now,
  };
}

async function apiOrFirestore<T>(
  apiCall: () => Promise<T>,
  firestoreCall: () => Promise<T>,
): Promise<T> {
  try {
    return await apiCall();
  } catch {
    return firestoreCall();
  }
}

export async function createShop(input: {
  name: string;
  sellerId: number;
  description?: string;
  phone?: string;
  email?: string;
  city?: string;
  address?: string;
  isActive?: boolean;
}): Promise<Shop> {
  return apiOrFirestore(
    async () =>
      apiFetch<Shop>(API_ROUTES.shops, {
        method: "POST",
        body: JSON.stringify({
          name: input.name,
          seller_id: input.sellerId,
          description: input.description,
          phone: input.phone,
          email: input.email,
          city: input.city,
          address: input.address,
          is_active: input.isActive ?? true,
        }),
      }),
    async () => {
      const id = Date.now() % 2_000_000_000;
      const shop: Shop = {
        id,
        sellerId: input.sellerId,
        name: input.name.trim(),
        description: input.description,
        phone: input.phone,
        email: input.email,
        city: input.city,
        address: input.address,
        isActive: input.isActive ?? true,
      };
      await setFirestoreDoc("shops", String(id), {
        ...shopToFirestore(shop),
        created_at: new Date().toISOString(),
      });
      return shop;
    },
  );
}

export async function updateShop(
  shopId: number,
  patch: Partial<{
    name: string;
    description: string;
    phone: string;
    email: string;
    city: string;
    address: string;
    isActive: boolean;
    sellerId: number;
  }>,
): Promise<Shop> {
  const body: Record<string, unknown> = {};
  if (patch.name !== undefined) body.name = patch.name;
  if (patch.description !== undefined) body.description = patch.description;
  if (patch.phone !== undefined) body.phone = patch.phone;
  if (patch.email !== undefined) body.email = patch.email;
  if (patch.city !== undefined) body.city = patch.city;
  if (patch.address !== undefined) body.address = patch.address;
  if (patch.isActive !== undefined) body.is_active = patch.isActive;
  if (patch.sellerId !== undefined) body.seller_id = patch.sellerId;

  return apiOrFirestore(
    () =>
      apiFetch<Shop>(API_ROUTES.shop(String(shopId)), {
        method: "PATCH",
        body: JSON.stringify(body),
      }),
    async () => {
      const existing = await getFirestoreDoc("shops", String(shopId));
      const merged = {
        id: shopId,
        sellerId: num(patch.sellerId ?? existing?.seller_id ?? existing?.sellerId),
        name: str(patch.name ?? existing?.name, "Shop"),
        description:
          patch.description !== undefined
            ? patch.description
            : existing?.description != null
              ? str(existing.description)
              : undefined,
        phone:
          patch.phone !== undefined
            ? patch.phone
            : existing?.phone != null
              ? str(existing.phone)
              : undefined,
        email:
          patch.email !== undefined
            ? patch.email
            : existing?.email != null
              ? str(existing.email)
              : undefined,
        city:
          patch.city !== undefined
            ? patch.city
            : existing?.city != null
              ? str(existing.city)
              : undefined,
        address:
          patch.address !== undefined
            ? patch.address
            : existing?.address != null
              ? str(existing.address)
              : undefined,
        isActive:
          patch.isActive ??
          (existing?.is_active == null && existing?.isActive == null
            ? true
            : Boolean(existing?.is_active ?? existing?.isActive)),
        logo: existing?.logo != null ? str(existing.logo) : undefined,
        latitude: existing?.latitude != null ? num(existing.latitude) : undefined,
        longitude: existing?.longitude != null ? num(existing.longitude) : undefined,
      } satisfies Shop;
      await setFirestoreDoc("shops", String(shopId), {
        ...shopToFirestore(merged),
        created_at: existing?.created_at ?? new Date().toISOString(),
      });
      return merged;
    },
  );
}

export async function deleteShop(shopId: number): Promise<void> {
  return apiOrFirestore(
    () =>
      apiFetch(API_ROUTES.shop(String(shopId)), {
        method: "DELETE",
      }).then(() => undefined),
    async () => {
      await deleteFirestoreDoc("shops", String(shopId));
      try {
        const products = await listCollectionDocs("products");
        await Promise.all(
          products
            .filter((p) => num(p.data.shop_id ?? p.data.shopId) === shopId)
            .map((p) => deleteFirestoreDoc("products", p.id)),
        );
      } catch (err) {
        console.warn("Product cleanup after shop delete failed:", err);
      }
    },
  );
}

export async function fetchAppSettings(): Promise<AppSettings> {
  return apiOrFirestore(
    () => apiFetch<AppSettings>(API_ROUTES.settings),
    async () => {
      const [minW, minUser] = await Promise.all([
        getFirestoreDoc("app_settings", "min_withdrawal"),
        getFirestoreDoc("app_settings", "min_withdrawal_user"),
      ]);
      return {
        withdrawalFeePercent: 0,
        minWithdrawal: num(minW?.value, DEFAULT_SETTINGS.minWithdrawal),
        minWithdrawalUser: num(minUser?.value, DEFAULT_SETTINGS.minWithdrawalUser),
      };
    },
  );
}

export async function saveAppSettings(settings: AppSettings): Promise<void> {
  const payload = {
    min_withdrawal: settings.minWithdrawal,
    min_withdrawal_user: settings.minWithdrawalUser,
  };
  return apiOrFirestore(
    () =>
      apiFetch(API_ROUTES.settings, {
        method: "PATCH",
        body: JSON.stringify(payload),
      }).then(() => undefined),
    async () => {
      const now = new Date().toISOString();
      await Promise.all(
        Object.entries(payload).map(([key, value]) =>
          setFirestoreDoc("app_settings", key, {
            key,
            value: String(value),
            updated_at: now,
          }),
        ),
      );
    },
  );
}

export async function fetchWithdrawals(): Promise<WithdrawalRecord[]> {
  return apiOrFirestore(
    () => apiFetch<WithdrawalRecord[]>(API_ROUTES.withdrawals),
    async () => {
      const [rows, users] = await Promise.all([
        listCollectionDocs("withdrawals"),
        listCollectionDocs("users").catch(() => []),
      ]);
      const userById = new Map(
        users.map((u) => [num(u.data.id, Number(u.id) || 0), u.data]),
      );
      return rows
        .map(({ id, data }) => {
          const userId = num(data.user_id ?? data.userId);
          const user = userById.get(userId);
          return {
            id: str(data.id, id),
            userId,
            amount: num(data.amount),
            fee: num(data.fee),
            netAmount: num(data.net_amount ?? data.netAmount),
            phone: str(data.phone),
            status: str(data.status, "pending"),
            reference: data.reference != null ? str(data.reference) : undefined,
            createdAt: str(data.created_at ?? data.createdAt, ""),
            processedAt:
              data.processed_at != null || data.processedAt != null
                ? str(data.processed_at ?? data.processedAt)
                : undefined,
            userName: user?.name != null ? str(user.name) : undefined,
            userEmail: user?.email != null ? str(user.email) : undefined,
            userRole: user?.role != null ? str(user.role) : undefined,
          } satisfies WithdrawalRecord;
        })
        .sort(
          (a, b) =>
            new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime(),
        );
    },
  );
}

export async function approveWithdrawal(id: string) {
  return apiFetch(API_ROUTES.withdrawalApprove(id), { method: "PATCH" });
}

export async function rejectWithdrawal(id: string, reason?: string) {
  return apiFetch(API_ROUTES.withdrawalReject(id), {
    method: "PATCH",
    body: JSON.stringify({ reason }),
  });
}

export type SellerApplication = {
  uid: string;
  name: string;
  email: string;
  shopName: string;
  shopLocation: string;
  nationalIdUrl?: string;
  nationalIdPath?: string;
  registrationCertUrl?: string;
  registrationCertPath?: string;
  approvalStatus: "pending" | "approved" | "rejected";
  rejectionReason?: string;
  createdAt?: string;
};

function hashUid(uid: string): number {
  let hash = 2166136261;
  for (let i = 0; i < uid.length; i += 1) {
    hash ^= uid.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return (hash >>> 0) || 1;
}

export async function fetchSellerApplications(): Promise<SellerApplication[]> {
  const fromApps = await listCollectionDocs("seller_applications").catch(() => []);
  const fromUsers = await listCollectionDocs("users").catch(() => []);
  const byUid = new Map<string, Record<string, unknown>>();
  for (const { id, data } of fromUsers) {
    byUid.set(str(data.uid, id), data);
  }
  for (const { id, data } of fromApps) {
    const uid = str(data.uid, id);
    byUid.set(uid, { ...(byUid.get(uid) ?? {}), ...data, uid });
  }
  const fromAppUids = new Set(
    fromApps.map(({ id, data }) => str(data.uid, id)),
  );
  const rows: SellerApplication[] = [];
  Array.from(byUid.entries()).forEach(([uid, data]) => {
    const role = str(data.role, "user").toLowerCase();
    const hasSellerKyc = Boolean(
      data.shop_name ||
        data.shopName ||
        data.national_id_url ||
        data.nationalIdUrl ||
        data.shop_location ||
        data.shopLocation,
    );
    let status = str(
      data.approval_status ?? data.approvalStatus,
      "",
    ).toLowerCase();
    const looksLikeSeller =
      fromAppUids.has(uid) ||
      role === "seller" ||
      hasSellerKyc ||
      status === "pending" ||
      status === "approved" ||
      status === "rejected";
    if (!looksLikeSeller) return;
    if (status !== "pending" && status !== "approved" && status !== "rejected") {
      status = "pending";
    }
    rows.push({
      uid,
      name: str(data.name, "Seller"),
      email: str(data.email),
      shopName: str(data.shop_name ?? data.shopName, str(data.name, "Shop")),
      shopLocation: str(data.shop_location ?? data.shopLocation),
      nationalIdUrl:
        data.national_id_url != null || data.nationalIdUrl != null
          ? str(data.national_id_url ?? data.nationalIdUrl)
          : undefined,
      nationalIdPath:
        data.national_id_path != null || data.nationalIdPath != null
          ? str(data.national_id_path ?? data.nationalIdPath)
          : undefined,
      registrationCertUrl:
        data.registration_cert_url != null || data.registrationCertUrl != null
          ? str(data.registration_cert_url ?? data.registrationCertUrl)
          : undefined,
      registrationCertPath:
        data.registration_cert_path != null || data.registrationCertPath != null
          ? str(data.registration_cert_path ?? data.registrationCertPath)
          : undefined,
      approvalStatus: status as SellerApplication["approvalStatus"],
      rejectionReason:
        data.rejection_reason != null || data.rejectionReason != null
          ? str(data.rejection_reason ?? data.rejectionReason)
          : undefined,
      createdAt: str(data.created_at ?? data.createdAt, ""),
    });
  });
  return rows.sort(
    (a, b) =>
      new Date(b.createdAt || 0).getTime() - new Date(a.createdAt || 0).getTime(),
  );
}

export async function approveSeller(app: SellerApplication): Promise<void> {
  const now = new Date().toISOString();
  const patch = {
    uid: app.uid,
    name: app.name,
    email: app.email,
    role: "seller",
    approval_status: "approved",
    rejection_reason: null,
    approved_at: now,
    updated_at: now,
    shop_name: app.shopName,
    shop_location: app.shopLocation,
  };
  await setFirestoreDoc("seller_applications", app.uid, patch);
  await setFirestoreDoc("users", app.uid, patch).catch((err) => {
    console.warn("Could not update users doc on approve:", err);
  });

  const shops = await listCollectionDocs("shops");
  const email = app.email.trim().toLowerCase();
  const alreadyHasShop = shops.some(({ data }) => {
    const shopEmail = str(data.email).trim().toLowerCase();
    const sellerUid = str(
      data.seller_uid ?? data.firebase_uid ?? data.uid ?? data.owner_uid,
    );
    return (email && shopEmail === email) || (sellerUid && sellerUid === app.uid);
  });
  if (alreadyHasShop) return;

  const sellerId = hashUid(app.uid);
  const shopId = Date.now() % 2_000_000_000;
  await setFirestoreDoc("shops", String(shopId), {
    id: shopId,
    seller_id: sellerId,
    seller_uid: app.uid,
    firebase_uid: app.uid,
    uid: app.uid,
    name: app.shopName || app.name,
    email: app.email,
    address: app.shopLocation || null,
    city: app.shopLocation || null,
    is_active: true,
    created_at: now,
    updated_at: now,
  });
}

export async function rejectSeller(
  uid: string,
  reason: string,
): Promise<void> {
  const now = new Date().toISOString();
  const patch = {
    approval_status: "rejected",
    rejection_reason: reason.trim() || "Not approved",
    updated_at: now,
  };
  await setFirestoreDoc("seller_applications", uid, patch);
  await setFirestoreDoc("users", uid, patch).catch((err) => {
    console.warn("Could not update users doc on reject:", err);
  });
}
