import fs from "node:fs";
import path from "node:path";
import type pg from "pg";

type Row = Record<string, unknown>;

type Store = {
  users: Row[];
  shops: Row[];
  orders: Row[];
  order_items: Row[];
  wallets: Row[];
  wallet_transactions: Row[];
  iotec_payments: Row[];
  withdrawals: Row[];
  app_settings: Row[];
  notifications: Row[];
  _seq: Record<string, number>;
};

const EMPTY: Store = {
  users: [],
  shops: [],
  orders: [],
  order_items: [],
  wallets: [],
  wallet_transactions: [],
  iotec_payments: [],
  withdrawals: [],
  app_settings: [],
  notifications: [],
  _seq: {},
};

let store: Store | null = null;
let filePath = "";

export function isSqliteUrl(url: string | undefined): boolean {
  return Boolean(url?.startsWith("sqlite:") || url?.startsWith("file:"));
}

function resolveFile(url: string): string {
  if (process.env.VERCEL) {
    return "/tmp/pikup.json";
  }
  const raw = url.replace(/^sqlite:/, "").replace(/^file:/, "");
  if (path.isAbsolute(raw)) return raw.endsWith(".json") ? raw : `${raw}.json`;
  const base = path.resolve(process.cwd(), raw);
  return base.endsWith(".json") ? base : `${base}.json`;
}

function seedPath(): string | null {
  const candidates = [
    path.resolve(process.cwd(), "data/pikup.json"),
    path.resolve(process.cwd(), "apps/api/data/pikup.json"),
  ];
  return candidates.find((p) => fs.existsSync(p)) ?? null;
}

function load(): Store {
  if (store) return store;
  const url = process.env.DATABASE_URL || "sqlite:./data/pikup.sqlite";
  filePath = resolveFile(url);
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  const seed = seedPath();
  if (!fs.existsSync(filePath) && seed) {
    fs.copyFileSync(seed, filePath);
  }
  if (fs.existsSync(filePath)) {
    const loaded = { ...EMPTY, ...JSON.parse(fs.readFileSync(filePath, "utf8")) } as Store;
    loaded.withdrawals = loaded.withdrawals ?? [];
    loaded.app_settings = loaded.app_settings ?? [];
    loaded.notifications = loaded.notifications ?? [];
    store = loaded;
  } else {
    store = structuredClone(EMPTY);
    persist();
  }
  return store!;
}

function persist() {
  if (!store || !filePath) return;
  try {
    fs.writeFileSync(filePath, JSON.stringify(store, null, 2));
  } catch (err) {
    console.warn("Could not persist local store:", err instanceof Error ? err.message : err);
  }
}

function nextId(table: string): number {
  const s = load();
  s._seq[table] = (s._seq[table] || 1000) + 1;
  return s._seq[table];
}

function matchSql(sql: string, re: RegExp): boolean {
  return re.test(sql.replace(/\s+/g, " ").trim());
}

function hydrate(row: Row): Row {
  const out = { ...row };
  if (typeof out.seller_ids === "string") {
    try {
      out.seller_ids = JSON.parse(out.seller_ids as string);
    } catch {
      out.seller_ids = [];
    }
  }
  return out;
}

/** Minimal SQL subset for local JSON store (payments + orders + users). */
export function sqliteQuery<T extends Row = Row>(
  text: string,
  params: unknown[] = [],
): pg.QueryResult<T> {
  const s = load();
  const sql = text.replace(/\bNOW\(\)/gi, "datetime('now')").trim();
  const norm = sql.replace(/\s+/g, " ");

  const result = (rows: Row[]): pg.QueryResult<T> => ({
    rows: rows.map((r) => hydrate(r) as T),
    rowCount: rows.length,
    command: "OK",
    oid: 0,
    fields: [],
  });

  if (matchSql(norm, /^SELECT 1(\s+as\s+\w+)?$/i)) {
    return result([{ ok: 1 }]);
  }

  // users by firebase_uid
  if (matchSql(norm, /SELECT .+ FROM users WHERE firebase_uid = \$1/i)) {
    const uid = String(params[0]);
    return result(s.users.filter((u) => u.firebase_uid === uid));
  }

  if (matchSql(norm, /INSERT INTO users \(id, firebase_uid, name, email, role\)/i)) {
    const [id, firebase_uid, name, email, role] = params;
    const existing = s.users.find((u) => u.firebase_uid === firebase_uid);
    if (existing) {
      existing.updated_at = new Date().toISOString();
      persist();
      return result([existing]);
    }
    const row = {
      id,
      firebase_uid,
      name,
      email,
      role,
      phone: null,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    s.users.push(row);
    persist();
    return result([row]);
  }

  if (matchSql(norm, /UPDATE users SET role = 'admin'/i)) {
    const id = Number(params[0]);
    const row = s.users.find((u) => Number(u.id) === id);
    if (row) {
      row.role = "admin";
      row.updated_at = new Date().toISOString();
      persist();
      return result([row]);
    }
    return result([]);
  }

  if (matchSql(norm, /UPDATE users SET .+ WHERE firebase_uid = \$/i)) {
    const uid = String(params[params.length - 1]);
    const row = s.users.find((u) => u.firebase_uid === uid);
    if (!row) return result([]);
    // Best-effort field parse from SET phone = $1, name = $2, role = $3, ...
    const setMatch = norm.match(/UPDATE users SET (.+) WHERE firebase_uid/i);
    const assignments = (setMatch?.[1] ?? "")
      .split(",")
      .map((part) => part.trim())
      .filter((part) => !/^updated_at\s*=/i.test(part));
    let paramIdx = 0;
    for (const assignment of assignments) {
      const m = assignment.match(/^(\w+)\s*=\s*\$\d+$/i);
      if (!m) continue;
      const key = m[1].toLowerCase();
      const value = params[paramIdx++];
      if (key === "phone") row.phone = value;
      else if (key === "fcm_token") row.fcm_token = value;
      else if (key === "name") row.name = value;
      else if (key === "role") row.role = value;
    }
    row.updated_at = new Date().toISOString();
    persist();
    return result([row]);
  }

  if (matchSql(norm, /SELECT id, firebase_uid, name, email, phone, role FROM users/i)) {
    return result(
      [...s.users].sort((a, b) =>
        String(b.created_at ?? "").localeCompare(String(a.created_at ?? "")),
      ),
    );
  }

  // iotec payments
  if (matchSql(norm, /INSERT INTO iotec_payments/i)) {
    const [tracking_id, payment_kind, order_id, user_id, amount, customer_phone, customer_name] =
      params;
    const existing = s.iotec_payments.find((p) => p.tracking_id === tracking_id);
    if (existing) {
      existing.updated_at = new Date().toISOString();
      persist();
      return result([]);
    }
    s.iotec_payments.push({
      id: nextId("iotec_payments"),
      tracking_id,
      payment_kind,
      order_id,
      user_id,
      amount,
      customer_phone,
      customer_name,
      status: "processing",
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    });
    persist();
    return result([]);
  }

  if (matchSql(norm, /UPDATE iotec_payments SET/i)) {
    // Find tracking id — last param for most of our queries
    const trackingId = String(params[params.length - 1]);
    const row = s.iotec_payments.find((p) => p.tracking_id === trackingId);
    if (!row) return result([]);
    if (/status = 'awaiting_payment'/i.test(norm)) {
      row.status = "awaiting_payment";
      row.transaction_id = params[0];
      row.iotec_status = params[1];
      row.payer = params[2];
    } else if (/status = 'success'/i.test(norm) && params.length === 1) {
      row.status = "success";
      row.iotec_status = "Success";
    } else if (/status = \$1/i.test(norm)) {
      row.status = params[0];
      row.iotec_status = params[1];
      row.error = params[2];
    } else if (/iotec_status = \$1/i.test(norm)) {
      row.iotec_status = params[0];
    } else if (/status = 'error'/i.test(norm)) {
      row.status = "error";
      row.error = params[0];
    }
    row.updated_at = new Date().toISOString();
    persist();
    return result([]);
  }

  if (matchSql(norm, /SELECT \* FROM iotec_payments WHERE tracking_id = \$1/i)) {
    return result(s.iotec_payments.filter((p) => p.tracking_id === params[0]));
  }

  // orders
  if (matchSql(norm, /INSERT INTO orders \(/i)) {
    const [
      id,
      user_id,
      shop_id,
      shop_name,
      seller_ids,
      total_amount,
      product_total,
      admin_commission,
      seller_amount,
      delivery_address,
      delivery_area,
      delivery_notes,
      delivery_latitude,
      delivery_longitude,
      phone,
      customer_name,
      payment_method,
      payment_status,
      payment_transaction_id,
      order_tracking_id,
      delivery_tracking_id,
      order_status,
      source,
    ] = params;
    const row = {
      id,
      user_id,
      shop_id,
      shop_name,
      seller_ids: Array.isArray(seller_ids) ? seller_ids : [],
      total_amount,
      product_total,
      transport_fee: 0,
      delivery_fee_amount: 0,
      delivery_fee_status: "none",
      admin_commission,
      seller_amount,
      delivery_address,
      delivery_area,
      delivery_notes,
      delivery_latitude,
      delivery_longitude,
      phone,
      customer_name,
      payment_method,
      payment_status,
      payment_transaction_id,
      order_tracking_id,
      delivery_tracking_id,
      order_status,
      source,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };
    s.orders.push(row);
    persist();
    return result([]);
  }

  if (matchSql(norm, /INSERT INTO order_items/i)) {
    const [order_id, product_id, product_name, product_image, shop_id, shop_name, quantity, price] =
      params;
    s.order_items.push({
      id: nextId("order_items"),
      order_id,
      product_id,
      product_name,
      product_image,
      shop_id,
      shop_name,
      quantity,
      price,
    });
    persist();
    return result([]);
  }

  if (matchSql(norm, /SELECT id FROM orders WHERE/i)) {
    const a = params[0];
    const b = params[1];
    return result(
      s.orders.filter(
        (o) =>
          Number(o.id) === Number(a) ||
          o.order_tracking_id === b ||
          o.order_tracking_id === a ||
          o.delivery_tracking_id === b ||
          o.delivery_tracking_id === a ||
          String(o.id) === String(a),
      ),
    );
  }

  if (matchSql(norm, /SELECT \* FROM orders WHERE id = \$1/i)) {
    return result(s.orders.filter((o) => String(o.id) === String(params[0])));
  }

  if (matchSql(norm, /SELECT \* FROM orders WHERE user_id = \$1/i)) {
    return result(
      s.orders
        .filter((o) => Number(o.user_id) === Number(params[0]))
        .sort((a, b) => String(b.created_at).localeCompare(String(a.created_at))),
    );
  }

  if (matchSql(norm, /SELECT \* FROM orders/i)) {
    return result(
      [...s.orders].sort((a, b) =>
        String(b.created_at).localeCompare(String(a.created_at)),
      ),
    );
  }

  if (matchSql(norm, /SELECT \* FROM order_items WHERE order_id = \$1/i)) {
    return result(s.order_items.filter((i) => Number(i.order_id) === Number(params[0])));
  }

  if (matchSql(norm, /UPDATE orders SET/i)) {
    const idParam = params[params.length - 1] ?? params[0];
    const row = s.orders.find(
      (o) => Number(o.id) === Number(idParam) || String(o.id) === String(idParam),
    );
    if (!row) return result([]);

    if (/delivery_fee_amount\s*=\s*\$1/i.test(norm) || /order_status\s*=\s*'delivery_quoted'/i.test(norm) || /order_status\s*=\s*\$3/i.test(norm) && /delivery_fee/i.test(norm)) {
      row.delivery_fee_amount = Number(params[0]) || 0;
      row.delivery_fee_status = String(params[1] ?? (row.delivery_fee_amount ? "quoted" : "paid"));
      row.order_status = String(params[2] ?? (Number(params[0]) > 0 ? "delivery_quoted" : "delivery_paid"));
      if (params[3] != null) row.courier_name = params[3];
      if (params[4] != null) row.courier_phone = params[4];
      if (params[5] != null) row.courier_notes = params[5];
      if (/payout_user_id/i.test(norm) && params[6] != null) {
        row.payout_user_id = Number(params[6]);
      }
    } else if (/order_status\s*=\s*'on_for_delivery'/i.test(norm)) {
      row.order_status = "on_for_delivery";
      if (params[0] != null) row.courier_name = params[0];
      if (params[1] != null) row.courier_phone = params[1];
      if (params[2] != null) row.courier_notes = params[2];
    } else if (/order_status\s*=\s*'delivered'/i.test(norm)) {
      row.order_status = "delivered";
    } else if (/payment_status\s*=\s*'paid'/i.test(norm)) {
      row.payment_status = "paid";
      // settleProductPayment: order_status = $2, tx = $3
      if (/order_status\s*=\s*\$2/i.test(norm)) {
        row.order_status = String(params[1] ?? row.order_status);
        if (params[2] != null) row.payment_transaction_id = params[2];
      } else {
        row.order_status = "received";
        if (params.length >= 2) {
          row.payment_transaction_id = params[1] ?? row.payment_transaction_id;
        }
      }
    } else if (/seller_settled_at/i.test(norm)) {
      row.seller_settled_at = new Date().toISOString();
    } else if (/delivery_fee_settled_at/i.test(norm)) {
      row.delivery_fee_settled_at = new Date().toISOString();
    } else if (/delivery_fee_status\s*=\s*'paid'/i.test(norm)) {
      row.delivery_fee_status = "paid";
      if (/order_status/i.test(norm)) row.order_status = "delivery_paid";
    }

    row.updated_at = new Date().toISOString();
    persist();
    return result([row]);
  }

  if (matchSql(norm, /SELECT id FROM users WHERE id = \$1/i)) {
    return result(s.users.filter((u) => Number(u.id) === Number(params[0])));
  }

  if (matchSql(norm, /SELECT id, name, email, role FROM users WHERE role = \$1/i)) {
    return result(s.users.filter((u) => String(u.role) === String(params[0])));
  }

  // wallets — no-op friendly
  if (matchSql(norm, /INSERT INTO wallets/i)) {
    const userId = Number(params[0]);
    if (!s.wallets.find((w) => Number(w.user_id) === userId)) {
      s.wallets.push({
        user_id: userId,
        balance: 0,
        total_earned: 0,
        total_withdrawn: 0,
      });
      persist();
    }
    return result([]);
  }

  if (matchSql(norm, /SELECT id FROM wallet_transactions/i)) {
    return result(
      s.wallet_transactions.filter(
        (t) =>
          Number(t.user_id) === Number(params[0]) &&
          Number(t.order_id) === Number(params[1]) &&
          t.type === params[2],
      ),
    );
  }

  if (matchSql(norm, /INSERT INTO wallet_transactions/i)) {
    const isWithdrawal = /'withdrawal'/i.test(norm);
    if (isWithdrawal) {
      s.wallet_transactions.push({
        id: nextId("wallet_transactions"),
        user_id: params[0],
        order_id: null,
        type: "withdrawal",
        amount: params[1],
        status: params[2] ?? "pending",
        reference: params[3] ?? params[2],
        created_at: new Date().toISOString(),
      });
    } else {
      s.wallet_transactions.push({
        id: nextId("wallet_transactions"),
        user_id: params[0],
        order_id: params[1],
        type: params[2],
        amount: params[3],
        status: "completed",
        reference: params[4],
        created_at: new Date().toISOString(),
      });
    }
    persist();
    return result([]);
  }

  if (matchSql(norm, /UPDATE wallet_transactions SET status/i)) {
    const statusMatch = norm.match(/status\s*=\s*'(\w+)'/i);
    const ref = String(params[0]);
    for (const t of s.wallet_transactions) {
      if (String(t.reference) === ref) {
        t.status = statusMatch?.[1] ?? params[0];
      }
    }
    // Also handle status = $1 WHERE reference = $2
    if (/status\s*=\s*\$1/i.test(norm)) {
      for (const t of s.wallet_transactions) {
        if (String(t.reference) === String(params[1])) t.status = params[0];
      }
    }
    persist();
    return result([]);
  }

  if (matchSql(norm, /UPDATE wallets SET balance/i)) {
    const amount = Number(params[0]);
    const userId = Number(params[1]);
    const w = s.wallets.find((x) => Number(x.user_id) === userId);
    if (w) {
      if (/total_withdrawn\s*=\s*total_withdrawn\s*\+/i.test(norm) || /balance\s*=\s*balance\s*-/i.test(norm)) {
        // Debit for withdrawal (amount is positive deduction)
        w.balance = Number(w.balance || 0) - Math.abs(amount);
        w.total_withdrawn = Number(w.total_withdrawn || 0) + Math.abs(amount);
      } else if (/total_withdrawn\s*=\s*total_withdrawn\s*-/i.test(norm)) {
        // Rollback failed withdrawal
        w.balance = Number(w.balance || 0) + Math.abs(amount);
        w.total_withdrawn = Number(w.total_withdrawn || 0) - Math.abs(amount);
      } else {
        w.balance = Number(w.balance || 0) + amount;
        w.total_earned = Number(w.total_earned || 0) + amount;
      }
      w.updated_at = new Date().toISOString();
      persist();
    }
    return result([]);
  }

  if (matchSql(norm, /SELECT \* FROM wallets WHERE user_id = \$1/i)) {
    return result(s.wallets.filter((w) => Number(w.user_id) === Number(params[0])));
  }

  if (matchSql(norm, /SELECT seller_id FROM shops WHERE id = \$1/i)) {
    return result(s.shops.filter((x) => Number(x.id) === Number(params[0])));
  }

  // withdrawals
  if (matchSql(norm, /INSERT INTO withdrawals/i)) {
    s.withdrawals = s.withdrawals || [];
    s.withdrawals.push({
      id: params[0],
      user_id: params[1],
      amount: params[2],
      fee: params[3],
      net_amount: params[4],
      phone: params[5],
      status: params[6] ?? "pending",
      reference: params[7] ?? params[6],
      created_at: new Date().toISOString(),
    });
    persist();
    return result([]);
  }

  if (matchSql(norm, /UPDATE withdrawals SET/i)) {
    s.withdrawals = s.withdrawals || [];
    const key = String(params[params.length - 1]);
    const row = s.withdrawals.find(
      (w) => String(w.id) === key || String(w.reference) === key,
    );
    if (row) {
      if (params[0] != null && /status/i.test(norm)) {
        row.status = params[0];
      }
      if (params.length >= 4 && /iotec_id/i.test(norm)) {
        row.iotec_id = params[1];
        row.iotec_response = params[2];
        row.processed_at = new Date().toISOString();
      } else if (/iotec_response/i.test(norm) && params[1] != null) {
        row.iotec_response = params[1];
      }
      row.updated_at = new Date().toISOString();
      persist();
      return result([row]);
    }
    return result([]);
  }

  if (matchSql(norm, /SELECT \* FROM withdrawals WHERE id = \$1/i)) {
    s.withdrawals = s.withdrawals || [];
    return result(s.withdrawals.filter((w) => String(w.id) === String(params[0])));
  }

  if (matchSql(norm, /SELECT \* FROM withdrawals WHERE user_id = \$1/i)) {
    s.withdrawals = s.withdrawals || [];
    return result(
      s.withdrawals
        .filter((w) => Number(w.user_id) === Number(params[0]))
        .sort((a, b) => String(b.created_at).localeCompare(String(a.created_at))),
    );
  }

  if (matchSql(norm, /FROM withdrawals/i)) {
    s.withdrawals = s.withdrawals || [];
    const rows = [...s.withdrawals].sort((a, b) =>
      String(b.created_at).localeCompare(String(a.created_at)),
    );
    return result(
      rows.map((w) => {
        const user = s.users.find((u) => Number(u.id) === Number(w.user_id));
        return {
          ...w,
          user_name: user?.name,
          user_email: user?.email,
          user_role: user?.role,
        };
      }),
    );
  }

  if (matchSql(norm, /FROM wallet_transactions WHERE user_id = \$1/i)) {
    return result(
      s.wallet_transactions
        .filter((t) => Number(t.user_id) === Number(params[0]))
        .sort((a, b) => String(b.created_at).localeCompare(String(a.created_at))),
    );
  }

  if (matchSql(norm, /SELECT key, value FROM app_settings/i)) {
    s.app_settings = s.app_settings || [];
    if (!s.app_settings.length) {
      s.app_settings = [
        { key: "withdrawal_fee", value: "500" },
        { key: "min_withdrawal", value: "5000" },
        { key: "min_withdrawal_user", value: "15000" },
      ];
    }
    return result(s.app_settings);
  }

  if (matchSql(norm, /SELECT \* FROM wallets WHERE user_id = \$1/i)) {
    return result(s.wallets.filter((w) => Number(w.user_id) === Number(params[0])));
  }

  if (matchSql(norm, /INSERT INTO notifications/i)) {
    s.notifications = s.notifications ?? [];
    s.notifications.unshift({
      id: nextId("notifications"),
      user_id: params[0],
      role: params[1],
      title: params[2],
      body: params[3],
      type: params[4],
      order_id: params[5],
      shop_name: params[6],
      is_read: false,
      created_at: new Date().toISOString(),
    });
    persist();
    return result([]);
  }

  if (matchSql(norm, /SELECT \* FROM notifications WHERE user_id = \$1/i)) {
    const rows = (s.notifications ?? [])
      .filter((n) => Number(n.user_id) === Number(params[0]))
      .sort((a, b) =>
        String(b.created_at ?? "").localeCompare(String(a.created_at ?? "")),
      )
      .slice(0, 80);
    return result(rows);
  }

  if (matchSql(norm, /UPDATE notifications SET is_read = true WHERE user_id = \$1 AND id = \$2/i)) {
    for (const row of s.notifications ?? []) {
      if (Number(row.user_id) === Number(params[0]) && Number(row.id) === Number(params[1])) {
        row.is_read = true;
      }
    }
    persist();
    return result([]);
  }

  if (matchSql(norm, /UPDATE notifications SET is_read = true WHERE user_id = \$1/i)) {
    for (const row of s.notifications ?? []) {
      if (Number(row.user_id) === Number(params[0])) row.is_read = true;
    }
    persist();
    return result([]);
  }

  console.warn("localStore unsupported SQL:", norm.slice(0, 160), params);
  return result([]);
}

export function closeSqlite() {
  store = null;
}
