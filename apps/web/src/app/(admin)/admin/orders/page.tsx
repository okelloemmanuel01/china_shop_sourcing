"use client";

import { useEffect, useState } from "react";
import type { Order } from "@pikup/shared";
import { subscribeOrders } from "@/lib/firestore";

export default function AdminOrdersPage() {
  const [orders, setOrders] = useState<Order[] | null>(null);

  useEffect(() => subscribeOrders({}, setOrders), []);

  return (
    <div>
      <h1 className="font-display text-lg font-bold">All Orders</h1>
      {orders === null && (
        <p className="mt-4 text-sm text-neutral-500">Loading orders…</p>
      )}
      <ul className="mt-4 space-y-2">
        {(orders ?? []).map((o) => (
          <li key={o.id} className="card p-3 text-sm">
            <div className="flex justify-between">
              <span>#{o.id.slice(0, 8)}</span>
              <span className="capitalize">{o.status.replaceAll("_", " ")}</span>
            </div>
            <p className="mt-1 text-xs text-neutral-600">{o.deliveryAddress}</p>
            <p className="font-bold">UGX {o.totalAmount.toLocaleString()}</p>
          </li>
        ))}
        {orders && !orders.length && (
          <p className="text-sm text-neutral-500">No orders yet</p>
        )}
      </ul>
    </div>
  );
}
