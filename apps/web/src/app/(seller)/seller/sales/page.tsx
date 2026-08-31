"use client";

import { useEffect, useMemo, useState } from "react";
import type { Order, Shop } from "@pikup/shared";
import { useAuth } from "@/lib/auth";
import { subscribeOrders, subscribeShops } from "@/lib/firestore";
import { findShopForSeller, orderBelongsToSeller } from "@/lib/sellerShop";

export default function SellerSalesPage() {
  const { profile } = useAuth();
  const [orders, setOrders] = useState<Order[]>([]);
  const [shops, setShops] = useState<Shop[]>([]);

  useEffect(() => subscribeShops(setShops), []);
  const myShop = useMemo(
    () => findShopForSeller(shops, profile),
    [shops, profile],
  );

  useEffect(() => subscribeOrders({}, setOrders), []);

  const visible = useMemo(
    () => orders.filter((o) => orderBelongsToSeller(o, myShop, profile)),
    [orders, myShop, profile],
  );

  const completed = visible.filter(
    (o) =>
      !["awaiting_payment", "cancelled", "canceled"].includes(
        o.status.toLowerCase(),
      ),
  );
  const revenue = completed.reduce(
    (s, o) => s + (o.productTotal ?? o.totalAmount),
    0,
  );

  return (
    <div className="card p-4">
      <h1 className="font-display text-lg font-bold">Sales</h1>
      {myShop && (
        <p className="mt-1 text-xs text-neutral-500">{myShop.name}</p>
      )}
      <p className="mt-4 text-2xl font-bold">UGX {revenue.toLocaleString()}</p>
      <p className="text-xs text-neutral-500">
        {completed.length} paid order{completed.length === 1 ? "" : "s"}
      </p>
    </div>
  );
}
