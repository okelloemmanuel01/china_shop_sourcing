"use client";

import { useCallback, useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { IoTecPaymentPanel } from "@/components/IoTecPaymentPanel";
import { isIotecSandbox } from "@/lib/iotec";
import { useAuth } from "@/lib/auth";
import { useCart } from "@/lib/cart";
import { useNotifications } from "@/lib/notifications";
import { catalogImageUrl } from "@/lib/productImage";
import {
  findCartShop,
  placeCompatibleOrder,
  type DeliveryDetails,
} from "@/lib/orders";
import { isPackPriced, orderLineTotal, packCount, pricePackLabel } from "@pikup/shared";
import type { Shop } from "@pikup/shared";

export default function CheckoutPage() {
  const { items, total, clear, shopId, shopName } = useCart();
  const { profile } = useAuth();
  const { notifyLocal } = useNotifications();
  const router = useRouter();
  const [shop, setShop] = useState<Shop | null>(null);
  const [name, setName] = useState(profile?.name ?? "");
  const [phone, setPhone] = useState(profile?.phone ?? "");
  const [address, setAddress] = useState("");
  const [city, setCity] = useState("");
  const [notes, setNotes] = useState("");
  const [latitude, setLatitude] = useState<number>();
  const [longitude, setLongitude] = useState<number>();
  const [locating, setLocating] = useState(false);
  const [error, setError] = useState("");
  const [successId, setSuccessId] = useState<number>();
  const [showIotec, setShowIotec] = useState(false);
  const [trackingId, setTrackingId] = useState("");

  useEffect(() => {
    setName((current) => current || profile?.name || "");
    setPhone((current) => current || profile?.phone || "");
  }, [profile]);

  useEffect(() => {
    findCartShop(shopId).then(setShop).catch(() => setShop(null));
  }, [shopId]);

  const grandTotal = total;

  function useCurrentLocation() {
    setError("");
    if (!navigator.geolocation) {
      setError("Location is not supported by this browser.");
      return;
    }
    setLocating(true);
    navigator.geolocation.getCurrentPosition(
      (position) => {
        setLatitude(position.coords.latitude);
        setLongitude(position.coords.longitude);
        setLocating(false);
      },
      () => {
        setError(
          "Could not access your location. Allow location permission or enter the address manually.",
        );
        setLocating(false);
      },
      { enableHighAccuracy: true, timeout: 12000 },
    );
  }

  function deliveryPayload(): DeliveryDetails {
    return {
      name,
      phone,
      address,
      city,
      notes,
      latitude,
      longitude,
    };
  }

  const createOrder = useCallback(
    async (
      paymentStatus: "pending" | "paid",
      extras?: { paymentTransactionId?: string; orderTrackingId?: string },
    ): Promise<number> => {
      if (!profile) throw new Error("Please sign in again.");
      return placeCompatibleOrder({
        profile,
        items,
        shop,
        delivery: deliveryPayload(),
        paymentMethod: "iotec_pay",
        paymentStatus,
        paymentTransactionId: extras?.paymentTransactionId,
        orderTrackingId: extras?.orderTrackingId,
      });
    },
    [profile, items, shop, name, phone, address, city, notes, latitude, longitude],
  );

  async function submitCheckout(e: React.FormEvent) {
    e.preventDefault();
    if (!profile) return;
    setError("");

    if (!name.trim() || !phone.trim() || !address.trim() || !city.trim()) {
      setError("Please fill in all required delivery fields.");
      return;
    }

    const id = `ORD_${profile.id ?? "web"}_${Date.now()}`;
    setTrackingId(id);
    setShowIotec(true);
  }

  const handleIotecPaid = useCallback(
    async (result: { transactionId?: string; mock?: boolean }) => {
      if (result.mock && !isIotecSandbox()) {
        throw new Error(
          "Payment ran in test mode. No Mobile Money prompt was sent. Configure live IoTec on the server.",
        );
      }
      const orderId = await createOrder("paid", {
        paymentTransactionId: result.transactionId,
        orderTrackingId: trackingId,
      });
      clear();
      setShowIotec(false);
      setSuccessId(orderId);
      notifyLocal({
        title: "Order placed",
        body: `Order #${orderId} was sent to the seller. We’ll update you when delivery is quoted.`,
        href: "/orders/",
      });
    },
    [clear, createOrder, trackingId, notifyLocal],
  );

  if (!items.length && !successId) {
    return (
      <div className="py-12 text-center">
        <p className="text-sm text-neutral-500">Your cart is empty.</p>
        <Link href="/home/" className="btn-primary mt-4 inline-block">
          Browse products
        </Link>
      </div>
    );
  }

  return (
    <>
      <div className="mb-5">
        <Link href="/cart/" className="text-xs text-neutral-500 hover:text-black">
          ← Back to cart
        </Link>
        <h1 className="mt-2 font-display text-2xl font-bold">Checkout</h1>
        <div className="mt-3 flex max-w-md items-center gap-2 text-[10px] font-semibold">
          <span className="rounded-full bg-black px-3 py-1 text-white">
            1 · Delivery
          </span>
          <span className="h-px flex-1 bg-neutral-200" />
          <span className="rounded-full bg-black px-3 py-1 text-white">
            2 · Payment
          </span>
          <span className="h-px flex-1 bg-neutral-200" />
          <span className="rounded-full bg-neutral-200 px-3 py-1 text-neutral-500">
            3 · Done
          </span>
        </div>
      </div>

      <form
        onSubmit={submitCheckout}
        className="grid items-start gap-5 lg:grid-cols-[minmax(0,1.5fr)_minmax(300px,0.7fr)]"
      >
        <div className="space-y-4">
          <section className="card p-4 sm:p-5">
            <div className="mb-4 flex items-center gap-3">
              <span className="flex h-9 w-9 items-center justify-center rounded-full bg-black text-white">
                1
              </span>
              <div>
                <h2 className="font-display font-bold">Contact details</h2>
                <p className="text-[11px] text-neutral-500">
                  We’ll call this number during delivery
                </p>
              </div>
            </div>
            <div className="grid gap-3 sm:grid-cols-2">
              <label className="text-xs font-semibold">
                Full name
                <input
                  className="input mt-1"
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  required
                />
              </label>
              <label className="text-xs font-semibold">
                Phone number
                <input
                  className="input mt-1"
                  type="tel"
                  placeholder="07…"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  required
                />
              </label>
            </div>
          </section>

          <section className="card p-4 sm:p-5">
            <div className="mb-4 flex items-center justify-between gap-3">
              <div className="flex items-center gap-3">
                <span className="flex h-9 w-9 items-center justify-center rounded-full bg-black text-white">
                  2
                </span>
                <div>
                  <h2 className="font-display font-bold">Delivery address</h2>
                  <p className="text-[11px] text-neutral-500">
                    Where your order will be delivered
                  </p>
                </div>
              </div>
              <button
                type="button"
                onClick={useCurrentLocation}
                className="rounded-lg bg-neutral-100 px-3 py-2 text-[11px] font-semibold transition hover:bg-neutral-200"
              >
                {locating ? "Locating…" : "⌖ Use my location"}
              </button>
            </div>
            <div className="space-y-3">
              <label className="block text-xs font-semibold">
                Street / landmark
                <input
                  className="input mt-1"
                  placeholder="Building, road or nearby landmark"
                  value={address}
                  onChange={(e) => setAddress(e.target.value)}
                  required
                />
              </label>
              <label className="block text-xs font-semibold">
                Area / city
                <input
                  className="input mt-1"
                  placeholder="e.g. Ntinda, Kampala"
                  value={city}
                  onChange={(e) => setCity(e.target.value)}
                  required
                />
              </label>
              <label className="block text-xs font-semibold">
                Delivery notes{" "}
                <span className="font-normal text-neutral-400">(optional)</span>
                <textarea
                  className="input mt-1 min-h-20 resize-y"
                  placeholder="Gate color, floor, or delivery instructions"
                  value={notes}
                  onChange={(e) => setNotes(e.target.value)}
                />
              </label>
              {latitude != null && longitude != null && (
                <div className="rounded-lg bg-green-50 p-3 text-xs text-green-800">
                  ✓ Location saved for delivery
                </div>
              )}
            </div>
          </section>

          <section className="card p-4 sm:p-5">
            <div className="mb-4 flex items-center gap-3">
              <span className="flex h-9 w-9 items-center justify-center rounded-full bg-black text-white">
                3
              </span>
              <div>
                <h2 className="font-display font-bold">Payment method</h2>
                <p className="text-[11px] text-neutral-500">
                  Orders are paid with Mobile Money before delivery
                </p>
              </div>
            </div>

            <div className="w-full rounded-xl border-2 border-green-600 bg-green-50 p-4 text-left">
              <div className="flex items-center gap-3">
                <span className="flex h-10 w-10 items-center justify-center rounded-full bg-green-600 text-white">
                  📱
                </span>
                <div className="flex-1">
                  <p className="text-sm font-bold">ioTec Pay · Mobile Money</p>
                  <p className="text-[11px] text-neutral-500">
                    Pay now with MTN or Airtel Money
                  </p>
                </div>
                <span className="text-lg text-green-700">●</span>
              </div>
            </div>
          </section>
        </div>

        <aside className="card overflow-hidden lg:sticky lg:top-5">
          <div className="border-b p-4">
            <p className="text-[10px] font-semibold uppercase tracking-widest text-neutral-400">
              Order from
            </p>
            <h2 className="mt-1 font-display text-lg font-bold">
              {shop?.name ?? shopName ?? "China Shop Sourcing shop"}
            </h2>
          </div>
          <div className="max-h-64 space-y-3 overflow-y-auto p-4">
            {items.map(({ product, quantity }) => (
              <div key={product.id} className="flex items-center gap-3">
                {product.image && (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img
                    src={catalogImageUrl(product.image, 120)}
                    alt=""
                    loading="lazy"
                    decoding="async"
                    className="h-12 w-12 rounded-lg object-cover"
                  />
                )}
                <div className="min-w-0 flex-1">
                  <p className="truncate text-xs font-semibold">{product.name}</p>
                  <p className="text-[10px] text-neutral-500">
                    {isPackPriced(product)
                      ? `${packCount(product, quantity)} ${product.orderUnit === "dozen" ? "dozen" : "carton"}${packCount(product, quantity) === 1 ? "" : "s"} · ${quantity} pcs`
                      : `${quantity} pcs`}
                    {" · "}
                    UGX {orderLineTotal(product, quantity).toLocaleString()}
                    {pricePackLabel(product) ?? ""}
                  </p>
                </div>
              </div>
            ))}
          </div>
          <div className="space-y-2 border-t bg-neutral-50 p-4 text-sm">
            <p className="flex justify-between text-neutral-500">
              <span>Products</span>
              <span>UGX {total.toLocaleString()}</span>
            </p>
            <p className="text-[11px] text-neutral-400">
              Delivery fee is quoted separately by the seller after you order.
            </p>
            <div className="h-px bg-neutral-200" />
            <p className="flex justify-between text-base font-bold">
              <span>Total</span>
              <span>UGX {grandTotal.toLocaleString()}</span>
            </p>
            {error && (
              <p className="rounded-lg bg-red-50 p-2 text-xs text-red-700">
                {error}
              </p>
            )}
            <button
              type="submit"
              className="btn-primary mt-2 w-full py-3"
            >
              Continue to Mobile Money
            </button>
            <p className="text-center text-[10px] text-neutral-400">
              You’ll confirm payment with your MoMo PIN next.
            </p>
          </div>
        </aside>
      </form>

      {showIotec && profile && (
        <IoTecPaymentPanel
          amount={grandTotal}
          customerName={name}
          defaultPhone={phone}
          orderTrackingId={trackingId}
          userId={profile.id}
          onPaid={handleIotecPaid}
          onCancel={() => setShowIotec(false)}
        />
      )}

      {successId && (
        <div className="fixed inset-0 z-[80] flex items-center justify-center bg-black/60 p-4">
          <div className="w-full max-w-sm rounded-2xl bg-white p-6 text-center shadow-2xl">
            <div className="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-green-100 text-3xl text-green-700">
              ✓
            </div>
            <h2 className="mt-4 font-display text-xl font-bold">Order placed!</h2>
            <p className="mt-2 text-sm text-neutral-500">
              Order #{successId} was sent to the seller. We’ll update you when
              it is confirmed.
            </p>
            <button
              type="button"
              className="btn-primary mt-5 w-full py-3"
              onClick={() => router.push("/orders/")}
            >
              Track my order
            </button>
            <button
              type="button"
              className="mt-3 text-xs text-neutral-500"
              onClick={() => router.push("/home/")}
            >
              Continue shopping
            </button>
          </div>
        </div>
      )}
    </>
  );
}
