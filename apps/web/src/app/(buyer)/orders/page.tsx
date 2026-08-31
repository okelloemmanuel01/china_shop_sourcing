"use client";

import { useEffect, useRef, useState } from "react";
import { deliveryTrackingIdFor, type Order, API_ROUTES } from "@pikup/shared";
import { IoTecPaymentPanel } from "@/components/IoTecPaymentPanel";
import { PikUpLoading } from "@/components/PikUpLoading";
import { useAuth } from "@/lib/auth";
import { apiFetch } from "@/lib/api";
import { confirmDelivered, subscribeOrders } from "@/lib/firestore";
import { useNotifications } from "@/lib/notifications";

const STEPS = [
  "received",
  "delivery_quoted",
  "delivery_paid",
  "on_for_delivery",
  "delivered",
];

export default function OrdersPage() {
  const { profile, firebaseUser, profileReady } = useAuth();
  const { notifyLocal } = useNotifications();
  const [orders, setOrders] = useState<Order[]>([]);
  const [loaded, setLoaded] = useState(false);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [refreshKey, setRefreshKey] = useState(0);
  const [payOrder, setPayOrder] = useState<Order | null>(null);
  const [busyId, setBusyId] = useState<string>();
  // Once we've shown a real list, later polling refreshes/effect re-runs
  // (e.g. profile.id resolving a moment after profile.phone does) shouldn't
  // blank the page back to the spinner — that's what made this page feel
  // like it kept reloading itself.
  const hasLoadedOnce = useRef(false);

  useEffect(() => {
    if (profile?.phone || typeof window === "undefined") return;
    const stored = window.localStorage.getItem("pikup_checkout_phone");
    if (!stored) return;
    void apiFetch(API_ROUTES.usersMe, {
      method: "PATCH",
      body: JSON.stringify({ phone: stored }),
    }).catch(() => {});
  }, [profile?.phone]);

  useEffect(() => {
    if (!firebaseUser || !profileReady) {
      if (!firebaseUser) {
        setLoaded(false);
        setLoadError(null);
        hasLoadedOnce.current = false;
      }
      return;
    }
    if (!hasLoadedOnce.current) {
      setLoaded(false);
    }
    setLoadError(null);
    let phoneHint = profile?.phone;
    if (!phoneHint && typeof window !== "undefined") {
      phoneHint = window.localStorage.getItem("pikup_checkout_phone") ?? undefined;
    }
    return subscribeOrders(
      { phone: phoneHint, scope: "buyer" },
      (list) => {
        setOrders(list);
        setLoaded(true);
        setLoadError(null);
        hasLoadedOnce.current = true;
      },
      (message) => {
        setLoadError(message);
        setLoaded(true);
      },
    );
  }, [firebaseUser, profileReady, profile?.phone, refreshKey]);

  async function handleConfirm(orderId: string) {
    setBusyId(orderId);
    try {
      await confirmDelivered(orderId);
      notifyLocal({
        title: "Delivery confirmed",
        body: "Thanks — the seller was notified that this order was delivered.",
        href: "/orders/",
      });
    } finally {
      setBusyId(undefined);
    }
  }

  if (!loaded) {
    return <PikUpLoading label="Loading your orders…" />;
  }

  if (loadError && !orders.length) {
    return (
      <div className="py-12 text-center">
        <h1 className="font-display text-xl font-bold">Could not load orders</h1>
        <p className="mt-2 text-sm text-neutral-500">{loadError}</p>
        <button
          type="button"
          className="btn-primary mt-5 px-6 py-2.5"
          onClick={() => {
            setLoadError(null);
            setRefreshKey((key) => key + 1);
          }}
        >
          Try again
        </button>
      </div>
    );
  }

  if (!orders.length) {
    return (
      <div className="py-12 text-center">
        <h1 className="font-display text-xl font-bold">No orders yet</h1>
        <p className="mt-1 text-sm text-neutral-500">
          Products you order will appear here.
        </p>
      </div>
    );
  }

  return (
    <div>
      <h1 className="font-display text-2xl font-bold">My Orders</h1>
      <ul className="mt-4 grid gap-4 md:grid-cols-2">
        {orders.map((o) => {
          const stepIndex = Math.max(0, STEPS.indexOf(o.status));
          return (
            <li key={o.id} className="card overflow-hidden">
              <div className="flex items-center justify-between border-b bg-neutral-50 p-4">
                <span className="text-sm font-bold">#{o.id.slice(-8)}</span>
                <span className="rounded-full bg-amber-100 px-3 py-1 text-[10px] font-bold capitalize text-amber-700">
                  {o.deliveryFeeAmount === 0 && o.status === "delivery_paid"
                    ? "free delivery"
                    : o.status.replaceAll("_", " ")}
                </span>
              </div>
              <div className="space-y-3 p-4">
                <p className="text-xs text-neutral-600">{o.deliveryAddress}</p>
                <div className="flex gap-1">
                  {STEPS.map((step, index) => (
                    <span
                      key={step}
                      className={`h-1.5 flex-1 rounded-full ${
                        index <= stepIndex ? "bg-black" : "bg-neutral-200"
                      }`}
                    />
                  ))}
                </div>
                <p className="text-sm font-bold">
                  Products: UGX {(o.productTotal ?? o.totalAmount).toLocaleString()}
                </p>
                {o.deliveryFeeAmount != null && o.deliveryFeeAmount > 0 && (
                  <p className="text-xs text-neutral-600">
                    Delivery fee: UGX {o.deliveryFeeAmount.toLocaleString()} (
                    {o.deliveryFeeStatus ?? "none"})
                  </p>
                )}
                {o.deliveryFeeAmount === 0 &&
                  (o.status === "delivery_paid" ||
                    o.status === "on_for_delivery" ||
                    o.status === "delivered" ||
                    o.deliveryFeeStatus === "paid") && (
                    <p className="text-xs font-semibold text-emerald-700">
                      Free delivery
                    </p>
                  )}
                {o.status === "delivery_quoted" &&
                  o.deliveryFeeAmount != null &&
                  o.deliveryFeeAmount > 0 && (
                  <button
                    type="button"
                    className="btn-primary w-full text-xs"
                    onClick={() => setPayOrder(o)}
                  >
                    Pay delivery fee
                  </button>
                )}
                {o.status === "on_for_delivery" && (
                  <div className="rounded-lg bg-neutral-50 p-3 text-xs">
                    <p className="font-semibold">Courier</p>
                    <p>{o.courierName ?? "—"}</p>
                    <p>{o.courierPhone ?? "—"}</p>
                    {o.courierNotes && <p className="mt-1">{o.courierNotes}</p>}
                    <button
                      type="button"
                      className="btn-primary mt-3 w-full text-xs"
                      disabled={busyId === o.id}
                      onClick={() => handleConfirm(o.id)}
                    >
                      Confirm delivered
                    </button>
                  </div>
                )}
              </div>
            </li>
          );
        })}
      </ul>

      {payOrder && profile && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/50 p-4">
          <div className="card max-w-md p-4">
            <IoTecPaymentPanel
              amount={payOrder.deliveryFeeAmount ?? 0}
              customerName={profile.name}
              defaultPhone={profile.phone ?? ""}
              orderTrackingId={
                payOrder.deliveryTrackingId ?? deliveryTrackingIdFor(payOrder.id)
              }
              userId={profile.id}
              paymentKind="delivery"
              onPaid={async () => {
                notifyLocal({
                  title: "Delivery fee paid",
                  body: "The seller can now send your order for delivery.",
                  href: "/orders/",
                });
                setPayOrder(null);
              }}
              onCancel={() => setPayOrder(null)}
            />
          </div>
        </div>
      )}
    </div>
  );
}
