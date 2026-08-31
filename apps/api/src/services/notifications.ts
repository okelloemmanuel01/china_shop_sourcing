import { query } from "../db/pool.js";

export type InboxRole = "user" | "seller" | "admin";

export type InboxRecord = {
  userId: number;
  role: InboxRole;
  title: string;
  body: string;
  type: string;
  orderId?: string | number;
  shopName?: string;
};

export type AppNotification = {
  id: number;
  userId: number;
  role: InboxRole;
  title: string;
  body: string;
  type: string;
  orderId?: string;
  shopName?: string;
  read: boolean;
  createdAt: string;
};

function asIso(value: unknown): string {
  if (value instanceof Date) return value.toISOString();
  return String(value ?? new Date().toISOString());
}

function mapRow(row: Record<string, unknown>): AppNotification {
  return {
    id: Number(row.id),
    userId: Number(row.user_id),
    role: (String(row.role || "user") as InboxRole),
    title: String(row.title ?? ""),
    body: String(row.body ?? ""),
    type: String(row.type ?? ""),
    orderId: row.order_id != null ? String(row.order_id) : undefined,
    shopName: row.shop_name != null ? String(row.shop_name) : undefined,
    read: row.is_read === true || row.is_read === 1 || row.is_read === "t",
    createdAt: asIso(row.created_at),
  };
}

export async function recordInbox(items: InboxRecord[]): Promise<void> {
  const rows = items.filter((item) => Number(item.userId) > 0);
  for (const item of rows) {
    try {
      await query(
        `INSERT INTO notifications (user_id, role, title, body, type, order_id, shop_name, is_read)
         VALUES ($1,$2,$3,$4,$5,$6,$7,false)`,
        [
          item.userId,
          item.role,
          item.title,
          item.body,
          item.type,
          item.orderId != null ? String(item.orderId) : null,
          item.shopName ?? null,
        ],
      );
    } catch (err) {
      console.warn("Notification inbox write failed:", err);
    }
  }
}

export async function listNotifications(
  userId: number,
  unreadOnly = false,
): Promise<AppNotification[]> {
  const result = await query(
    `SELECT * FROM notifications WHERE user_id = $1 ORDER BY created_at DESC LIMIT 80`,
    [userId],
  );
  const items = result.rows.map((row) => mapRow(row as Record<string, unknown>));
  return unreadOnly ? items.filter((item) => !item.read) : items;
}

export async function markNotificationsRead(
  userId: number,
  id?: number,
): Promise<void> {
  if (id != null && Number.isFinite(id)) {
    await query(
      `UPDATE notifications SET is_read = true WHERE user_id = $1 AND id = $2`,
      [userId, id],
    );
    return;
  }
  await query(`UPDATE notifications SET is_read = true WHERE user_id = $1`, [userId]);
}

export async function listAdminIds(): Promise<number[]> {
  const ids = new Set<number>();
  try {
    const admins = await query<{ id: number }>(
      `SELECT id, name, email, role FROM users WHERE role = $1`,
      ["admin"],
    );
    for (const row of admins.rows) {
      const id = Number(row.id);
      if (id > 0) ids.add(id);
    }
  } catch (err) {
    console.warn("Admin role lookup failed:", err);
  }

  const allowlist = (process.env.ADMIN_EMAILS || "")
    .split(",")
    .map((email) => email.trim().toLowerCase())
    .filter(Boolean);

  if (allowlist.length) {
    try {
      const users = await query<{ id: number; email: string }>(
        `SELECT id, firebase_uid, name, email, phone, role FROM users ORDER BY created_at DESC LIMIT 500`,
      );
      for (const row of users.rows) {
        if (allowlist.includes(String(row.email ?? "").toLowerCase())) {
          const id = Number(row.id);
          if (id > 0) ids.add(id);
        }
      }
    } catch (err) {
      console.warn("Admin email lookup failed:", err);
    }
  }

  return [...ids];
}
