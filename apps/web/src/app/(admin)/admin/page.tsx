"use client";

import { useEffect, useState } from "react";
import type { Order, Shop } from "@pikup/shared";
import {
  fetchAdminUsers,
  subscribeOrders,
  subscribeShops,
} from "@/lib/firestore";
import { fetchSellerApplications } from "@/lib/adminData";
import Link from "next/link";

export default function AdminDashboardPage() {
  const [shops, setShops] = useState<Shop[]>([]);
  const [orders, setOrders] = useState<Order[]>([]);
  const [users, setUsers] = useState(0);
  const [pendingSellers, setPendingSellers] = useState(0);
  const [ready, setReady] = useState(false);

  useEffect(() => subscribeShops(setShops), []);
  useEffect(() => subscribeOrders({}, setOrders), []);
  useEffect(() => {
    Promise.all([
      fetchAdminUsers()
        .then((rows) => setUsers(rows.length))
        .catch(() => setUsers(0)),
      fetchSellerApplications()
        .then((rows) =>
          setPendingSellers(rows.filter((r) => r.approvalStatus === "pending").length),
        )
        .catch(() => setPendingSellers(0)),
    ]).finally(() => setReady(true));
  }, []);

  return (
    <div>
      <h1 className="font-display text-xl font-bold">Admin Overview</h1>
      <div className="mt-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        <Link href="/admin/shops/" className="card p-4 transition hover:shadow-md">
          <p className="text-xs text-neutral-500">Shops</p>
          <p className="text-2xl font-bold">{shops.length}</p>
        </Link>
        <Link href="/admin/orders/" className="card p-4 transition hover:shadow-md">
          <p className="text-xs text-neutral-500">Orders</p>
          <p className="text-2xl font-bold">{orders.length}</p>
        </Link>
        <Link href="/admin/users/" className="card p-4 transition hover:shadow-md">
          <p className="text-xs text-neutral-500">Users</p>
          <p className="text-2xl font-bold">{ready ? users : "…"}</p>
        </Link>
        <Link href="/admin/approvals/" className="card p-4 transition hover:shadow-md">
          <p className="text-xs text-neutral-500">Pending sellers</p>
          <p className="text-2xl font-bold">{ready ? pendingSellers : "…"}</p>
        </Link>
        <Link href="/admin/wallet/" className="card p-4 transition hover:shadow-md">
          <p className="text-xs text-neutral-500">Commission wallet</p>
          <p className="text-2xl font-bold">Open</p>
        </Link>
        <Link href="/admin/withdrawals/" className="card p-4 transition hover:shadow-md">
          <p className="text-xs text-neutral-500">Seller withdrawals</p>
          <p className="text-2xl font-bold">Review</p>
        </Link>
      </div>
    </div>
  );
}
