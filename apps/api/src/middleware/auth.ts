import type { NextFunction, Request, Response } from "express";
import { admin, initFirebaseAdmin } from "../firebase-admin.js";
import { query } from "../db/pool.js";
import type { UserRole } from "../types.js";

initFirebaseAdmin();

async function verifyFirebaseToken(token: string): Promise<{
  uid: string;
  email: string;
  name: string;
}> {
  const clientEmail = process.env.FIREBASE_CLIENT_EMAIL;
  const privateKey = process.env.FIREBASE_PRIVATE_KEY;
  if (clientEmail && privateKey) {
    const decoded = await admin.auth().verifyIdToken(token);
    return {
      uid: decoded.uid,
      email: decoded.email ?? "",
      name: decoded.name ?? decoded.email?.split("@")[0] ?? "User",
    };
  }

  const apiKey = process.env.FIREBASE_WEB_API_KEY;
  if (!apiKey) {
    throw new Error("Firebase auth is not configured");
  }
  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=${apiKey}`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ idToken: token }),
    },
  );
  const body = (await res.json()) as {
    users?: Array<{ localId?: string; email?: string; displayName?: string }>;
    error?: { message?: string };
  };
  const user = body.users?.[0];
  if (!res.ok || !user?.localId) {
    throw new Error(body.error?.message || "Invalid token");
  }
  return {
    uid: user.localId,
    email: user.email ?? "",
    name: user.displayName ?? user.email?.split("@")[0] ?? "User",
  };
}

function hashUid(uid: string): number {
  let hash = 2166136261;
  for (let i = 0; i < uid.length; i += 1) {
    hash ^= uid.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return (hash >>> 0) || 1;
}

function adminEmails(): string[] {
  return (process.env.ADMIN_EMAILS || "")
    .split(",")
    .map((e) => e.trim().toLowerCase())
    .filter(Boolean);
}

function defaultRoleForEmail(email: string, fallback?: UserRole): UserRole {
  if (adminEmails().includes(email.trim().toLowerCase())) {
    return "admin";
  }
  return fallback ?? "user";
}

async function ensureUser(
  firebaseUid: string,
  defaults: { name: string; email: string; role?: UserRole },
) {
  const existing = await query<{
    id: number;
    firebase_uid: string;
    name: string;
    email: string;
    phone: string | null;
    role: UserRole;
  }>("SELECT id, firebase_uid, name, email, phone, role FROM users WHERE firebase_uid = $1", [
    firebaseUid,
  ]);

  if (existing.rows[0]) {
    const row = existing.rows[0];
    // Keep ADMIN_EMAILS accounts elevated even if they were inserted as "user".
    if (
      row.role !== "admin" &&
      adminEmails().includes((row.email || defaults.email).toLowerCase())
    ) {
      const promoted = await query<{
        id: number;
        firebase_uid: string;
        name: string;
        email: string;
        phone: string | null;
        role: UserRole;
      }>(
        `UPDATE users SET role = 'admin', updated_at = NOW()
         WHERE id = $1
         RETURNING id, firebase_uid, name, email, phone, role`,
        [row.id],
      );
      return promoted.rows[0] ?? row;
    }
    return applyFirestoreRole(firebaseUid, row);
  }

  const id = hashUid(firebaseUid);
  const role = defaultRoleForEmail(defaults.email, defaults.role);
  const inserted = await query<{
    id: number;
    firebase_uid: string;
    name: string;
    email: string;
    phone: string | null;
    role: UserRole;
  }>(
    `INSERT INTO users (id, firebase_uid, name, email, role)
     VALUES ($1, $2, $3, $4, $5)
     ON CONFLICT (firebase_uid) DO UPDATE SET updated_at = NOW()
     RETURNING id, firebase_uid, name, email, phone, role`,
    [id, firebaseUid, defaults.name, defaults.email, role],
  );
  const created = inserted.rows[0];
  if (!created) {
    throw new Error("Could not create user");
  }
  return applyFirestoreRole(firebaseUid, created);
}

// Firestore role-promotion check is a couple of extra reads on every request
// for plain "user" accounts (the common case). Cache a negative result briefly
// so it isn't repeated on every single API call — a real seller promotion is
// still picked up within this window on the next request after it expires.
const NEGATIVE_ROLE_CHECK_TTL_MS = 5 * 60 * 1000;
const recentlyCheckedNonSellers = new Map<string, number>();

/** Mobile/web sellers are often inserted as "user" on first API call. Promote from Firestore. */
async function applyFirestoreRole<T extends { id: number; role: UserRole; email: string }>(
  firebaseUid: string,
  row: T,
): Promise<T> {
  if (row.role === "admin" || !firebaseUid) return row;
  if (row.role === "seller") return row;
  const lastChecked = recentlyCheckedNonSellers.get(firebaseUid);
  if (lastChecked != null && Date.now() - lastChecked < NEGATIVE_ROLE_CHECK_TTL_MS) {
    return row;
  }
  try {
    if (!admin.apps.length) return row;
    const db = admin.firestore();
    const [userDoc, appDoc] = await Promise.all([
      db.collection("users").doc(firebaseUid).get(),
      db.collection("seller_applications").doc(firebaseUid).get(),
    ]);
    const userData = userDoc.data() ?? {};
    const appData = appDoc.data() ?? {};
    const fsRole = String(userData.role ?? appData.role ?? "").toLowerCase();
    const hasSellerKyc = Boolean(
      userData.shop_name ||
        userData.shopName ||
        userData.national_id_url ||
        userData.nationalIdUrl ||
        userData.shop_location ||
        userData.shopLocation ||
        appData.shop_name ||
        appData.shopName ||
        appData.national_id_url ||
        appData.nationalIdUrl,
    );
    let next: UserRole | null = null;
    if (fsRole === "seller" || hasSellerKyc) next = "seller";
    if (
      fsRole === "admin" &&
      adminEmails().includes((row.email || "").toLowerCase())
    ) {
      next = "admin";
    }
    if (!next) {
      const email = (row.email || "").trim().toLowerCase();
      if (email) {
        const shopSnap = await db
          .collection("shops")
          .where("email", "==", email)
          .limit(1)
          .get();
        if (!shopSnap.empty) next = "seller";
      }
    }
    if (!next) {
      recentlyCheckedNonSellers.set(firebaseUid, Date.now());
      return row;
    }
    recentlyCheckedNonSellers.delete(firebaseUid);
    const updated = await query<T & { firebase_uid: string; name: string; phone: string | null }>(
      `UPDATE users SET role = $1, updated_at = NOW()
       WHERE firebase_uid = $2
       RETURNING id, firebase_uid, name, email, phone, role`,
      [next, firebaseUid],
    );
    return updated.rows[0] ?? { ...row, role: next };
  } catch (err) {
    console.warn("Firestore role sync skipped:", err);
    return row;
  }
}

export async function requireAuth(req: Request, res: Response, next: NextFunction) {
  try {
    const header = req.headers.authorization;
    if (!header?.startsWith("Bearer ")) {
      res.status(401).json({ error: "Missing Authorization Bearer token" });
      return;
    }
    const token = header.slice(7);

    let uid = "";
    let email = "";
    let name = "User";

    if (process.env.LOCAL_UNSAFE_AUTH === "1" && !process.env.VERCEL) {
      // Local-only: decode Firebase ID token payload without Admin SDK certs.
      const payload = JSON.parse(
        Buffer.from(token.split(".")[1] ?? "", "base64url").toString("utf8") || "{}"
      ) as {
        user_id?: string;
        sub?: string;
        email?: string;
        name?: string;
      };
      uid = payload.user_id || payload.sub || "";
      email = payload.email ?? "";
      name = payload.name ?? (email.split("@")[0] || "User");
      if (!uid) throw new Error("Invalid local auth token");
    } else {
      const decoded = await verifyFirebaseToken(token);
      uid = decoded.uid;
      email = decoded.email;
      name = decoded.name;
    }

    req.firebaseUid = uid;
    req.firebaseEmail = email;
    req.firebaseName = name;

    const row = await ensureUser(uid, {
      name,
      email,
    });
    req.user = {
      id: row.id,
      firebaseUid: row.firebase_uid,
      name: row.name,
      email: row.email,
      phone: row.phone ?? undefined,
      role: row.role as UserRole,
    };
    next();
  } catch (err) {
    res.status(401).json({
      error: err instanceof Error ? err.message : "Unauthorized",
    });
  }
}

export function requireRole(...roles: UserRole[]) {
  return (req: Request, res: Response, next: NextFunction) => {
    if (!req.user || !roles.includes(req.user.role)) {
      res.status(403).json({ error: "Forbidden" });
      return;
    }
    next();
  };
}
