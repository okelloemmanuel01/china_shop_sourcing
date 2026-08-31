"use client";

import Link from "next/link";

export default function SellerDashboardPage() {
  return (
    <div>
      <h1 className="font-display text-xl font-bold">Seller Dashboard</h1>
      <p className="mt-1 text-sm text-neutral-600">
        Manage products, flash sales, and orders.
      </p>
      <div className="mt-4 grid gap-3 sm:grid-cols-2">
        <Link href="/seller/products/" className="card p-4 text-sm font-semibold">
          Products — add items & flash sales →
        </Link>
        <Link href="/seller/orders/" className="card p-4 text-sm font-semibold">
          Orders →
        </Link>
      </div>
    </div>
  );
}
