"use client";

import { useEffect, useMemo, useState } from "react";
import type { Shop } from "@pikup/shared";
import { useAuth } from "@/lib/auth";
import { subscribeShops } from "@/lib/firestore";
import { findShopForSeller } from "@/lib/sellerShop";

export default function SellerSettingsPage() {
  const { profile } = useAuth();
  const [shops, setShops] = useState<Shop[]>([]);

  useEffect(() => subscribeShops(setShops), []);

  const myShop = useMemo(
    () => findShopForSeller(shops, profile),
    [shops, profile],
  );

  return (
    <div className="card p-4">
      <h1 className="font-display text-lg font-bold">Shop Settings</h1>
      {myShop ? (
        <dl className="mt-4 space-y-2 text-sm">
          <div>
            <dt className="text-neutral-500">Name</dt>
            <dd className="font-semibold">{myShop.name}</dd>
          </div>
          <div>
            <dt className="text-neutral-500">City</dt>
            <dd>{myShop.city ?? "—"}</dd>
          </div>
          <div>
            <dt className="text-neutral-500">Phone</dt>
            <dd>{myShop.phone ?? "—"}</dd>
          </div>
          <div>
            <dt className="text-neutral-500">Status</dt>
            <dd>{myShop.isActive ? "Active" : "Inactive"}</dd>
          </div>
        </dl>
      ) : (
        <p className="mt-4 text-sm text-neutral-600">
          Create your shop from the China Shop Sourcing mobile seller app first.
        </p>
      )}
    </div>
  );
}
