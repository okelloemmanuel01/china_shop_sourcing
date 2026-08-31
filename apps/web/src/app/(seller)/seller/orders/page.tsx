"use client";

import { useEffect, useMemo, useState } from "react";
import type { Order, Shop } from "@pikup/shared";
import { useAuth } from "@/lib/auth";
import {
  dispatchOrder,
  quoteDeliveryFee,
  subscribeOrders,
  subscribeShops,
} from "@/lib/firestore";
import { findShopForSeller, orderBelongsToSeller } from "@/lib/sellerShop";
import { useNotifications } from "@/lib/notifications";

function parseFeeAmount(raw: string): number | null {
  const text = raw.trim();
  if (!text) return null;
  if (/^free$/i.test(text)) return 0;
  const match = text.replace(/,/g, "").match(/^\d+(?:\.\d+)?$/);
  if (!match) return null;
  return Number(match[0]);
}

export default function SellerOrdersPage() {
  const { profile, profileReady, firebaseUser } = useAuth();
  const { notifyLocal } = useNotifications();
  const [orders, setOrders] = useState<Order[]>([]);
  const [shops, setShops] = useState<Shop[]>([]);
  const [quoteFor, setQuoteFor] = useState<string>();
  const [fee, setFee] = useState("");
  const [courierName, setCourierName] = useState("");
  const [courierPhone, setCourierPhone] = useState("");
  const [courierNotes, setCourierNotes] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => subscribeShops(setShops), []);
  const myShop = useMemo(
    () => findShopForSeller(shops, profile),
    [shops, profile],
  );

  useEffect(() => {
    if (!firebaseUser || !profileReady) return;
    return subscribeOrders(
      {
        scope: "seller",
        shopId: myShop?.id,
        userId: profile?.id,
      },
      setOrders,
    );
  }, [firebaseUser, profileReady, profile?.id, myShop?.id]);

  const visibleOrders = useMemo(
    () => orders.filter((o) => orderBelongsToSeller(o, myShop, profile)),
    [orders, myShop, profile],
  );

  function openQuote(orderId: string) {
    setQuoteFor(orderId);
    setFee("");
    setCourierName("");
    setCourierPhone("");
    setCourierNotes("");
    setError("");
  }

  async function submitQuote(orderId: string, preset?: number) {
    const amount = preset ?? parseFeeAmount(fee);
    if (amount == null || amount < 0) {
      setError("Enter a delivery fee, 0, or Free");
      return;
    }
    setBusy(true);
    setError("");
    try {
      await quoteDeliveryFee(orderId, {
        amount,
        courier_name: courierName.trim() || undefined,
        courier_phone: courierPhone.trim() || undefined,
        courier_notes: courierNotes.trim() || undefined,
      });
      notifyLocal({
        title: amount === 0 ? "Free delivery set" : "Delivery quote sent",
        body:
          amount === 0
            ? "The buyer will not pay a delivery fee. Confirm the order to send it out."
            : `Buyer was asked to pay UGX ${amount.toLocaleString()} for delivery.`,
        href: "/seller/orders/",
      });
      setQuoteFor(undefined);
      setFee("");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not send quote");
    } finally {
      setBusy(false);
    }
  }

  async function submitDispatch(orderId: string) {
    setBusy(true);
    setError("");
    try {
      await dispatchOrder(orderId, {
        courier_name: courierName.trim() || undefined,
        courier_phone: courierPhone.trim() || undefined,
        courier_notes: courierNotes.trim() || undefined,
      });
      notifyLocal({
        title: "Order confirmed",
        body: "The order is on for delivery. The buyer was notified.",
        href: "/seller/orders/",
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not dispatch order");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <h1 className="font-display text-lg font-bold">Orders</h1>
      {myShop && (
        <p className="mt-1 text-xs text-neutral-500">
          Showing orders for {myShop.name}
        </p>
      )}
      {error && !quoteFor && (
        <p className="mt-2 text-sm text-red-600">{error}</p>
      )}
      <ul className="mt-4 space-y-3">
        {visibleOrders.map((o) => (
          <li key={o.id} className="card p-4 text-sm">
            <div className="flex justify-between gap-3">
              <span className="font-bold">#{o.id.slice(-8)}</span>
              <span className="capitalize">
                {o.deliveryFeeAmount === 0 && o.status === "delivery_paid"
                  ? "free delivery"
                  : o.status.replaceAll("_", " ")}
              </span>
            </div>
            <p className="mt-1 text-xs text-neutral-600">{o.deliveryAddress}</p>
            {(o.customerName || o.phone) && (
              <div className="mt-2 space-y-0.5 text-xs text-neutral-700">
                {o.customerName && <p>Customer: {o.customerName}</p>}
                {o.phone && <p>Phone: {o.phone}</p>}
              </div>
            )}
            <p className="mt-2 font-bold">
              UGX {(o.productTotal ?? o.totalAmount).toLocaleString()}
            </p>
            {o.deliveryFeeAmount != null && o.deliveryFeeAmount > 0 && (
              <p className="text-xs text-neutral-600">
                Delivery quote: UGX {o.deliveryFeeAmount.toLocaleString()} (
                {o.deliveryFeeStatus ?? "quoted"})
              </p>
            )}
            {o.deliveryFeeAmount === 0 &&
              (o.deliveryFeeStatus === "paid" || o.status === "delivery_paid") && (
                <p className="text-xs font-semibold text-emerald-700">
                  Free delivery
                </p>
              )}
            {o.status === "received" && (
              <button
                type="button"
                className="btn-primary mt-3 text-xs"
                onClick={() => openQuote(o.id)}
              >
                Quote delivery
              </button>
            )}
            {o.status === "delivery_paid" && (
              <button
                type="button"
                className="btn-primary mt-3 text-xs"
                disabled={busy}
                onClick={() => submitDispatch(o.id)}
              >
                Confirm and send for delivery
              </button>
            )}
            {quoteFor === o.id && (
              <div className="mt-3 space-y-2 border-t pt-3">
                <label className="block text-xs font-medium text-neutral-700">
                  Delivery fee (UGX)
                  <input
                    className="input mt-1"
                    inputMode="numeric"
                    placeholder="e.g. 15000, 0, or free"
                    value={fee}
                    onChange={(e) => setFee(e.target.value)}
                  />
                </label>
                <button
                  type="button"
                  className="rounded-lg border px-3 py-2 text-xs font-semibold"
                  disabled={busy}
                  onClick={() => void submitQuote(o.id, 0)}
                >
                  Set as free delivery
                </button>
                <input
                  className="input"
                  placeholder="Courier name"
                  value={courierName}
                  onChange={(e) => setCourierName(e.target.value)}
                />
                <input
                  className="input"
                  placeholder="Courier phone"
                  value={courierPhone}
                  onChange={(e) => setCourierPhone(e.target.value)}
                />
                <input
                  className="input"
                  placeholder="Courier notes (optional)"
                  value={courierNotes}
                  onChange={(e) => setCourierNotes(e.target.value)}
                />
                {error && <p className="text-xs text-red-600">{error}</p>}
                <button
                  type="button"
                  className="btn-primary w-full text-xs"
                  disabled={busy}
                  onClick={() => submitQuote(o.id)}
                >
                  {busy ? "Sending…" : "Save delivery fee"}
                </button>
              </div>
            )}
          </li>
        ))}
        {!visibleOrders.length && (
          <p className="text-sm text-neutral-500">
            {shops.length && !myShop
              ? "No shop linked to this seller account yet."
              : "No orders yet"}
          </p>
        )}
      </ul>
    </div>
  );
}
