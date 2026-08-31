"use client";

import { Suspense, useEffect, useState } from "react";
import { useSearchParams } from "next/navigation";
import Link from "next/link";
import { adjustOrderQuantity, finalPrice, minOrderQuantity, orderLineTotal, orderUnitLabel, pricePackLabel } from "@pikup/shared";
import { fetchProduct } from "@/lib/firestore";
import { catalogImageUrl } from "@/lib/productImage";
import { useCart } from "@/lib/cart";

function ProductDetailInner() {
  const params = useSearchParams();
  const id = params.get("id");
  const { addItem, replaceWith, shopName } = useCart();
  const [product, setProduct] = useState<Awaited<ReturnType<typeof fetchProduct>>>(null);
  const [msg, setMsg] = useState("");
  const [quantity, setQuantity] = useState(1);
  const [showShopConflict, setShowShopConflict] = useState(false);

  useEffect(() => {
    if (!id) return;
    fetchProduct(id).then((next) => {
      setProduct(next);
      if (next) setQuantity(minOrderQuantity(next));
    });
  }, [id]);

  if (!id) return <p className="text-sm">Missing product id</p>;
  if (!product) return <p className="text-sm text-neutral-500">Loading…</p>;

  return (
    <div className="grid gap-5 md:grid-cols-2">
      <div className="card relative overflow-hidden">
        {product.image ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img
            src={catalogImageUrl(product.image, 900)}
            alt={product.name}
            decoding="async"
            className="aspect-square h-full w-full object-cover"
          />
        ) : (
          <div className="flex aspect-square items-center justify-center bg-neutral-100 text-6xl text-neutral-300">
            ◇
          </div>
        )}
        {product.discountPrice != null &&
          product.discountPrice < product.price && (
            <span className="absolute left-4 top-4 rounded-full bg-flash px-3 py-1 text-xs font-bold text-white">
              {Math.round(
                ((product.price - product.discountPrice) / product.price) * 100,
              )}
              % OFF
            </span>
          )}
      </div>
      <div className="card flex flex-col p-5 md:p-7">
        <div className="mb-4 flex items-center justify-between">
          <Link href="/home/" className="text-xs text-neutral-500 hover:text-black">
            ← Continue shopping
          </Link>
          <span
            className={`rounded-full px-2.5 py-1 text-[10px] font-semibold ${
              product.stockQuantity > 0
                ? "bg-green-50 text-green-700"
                : "bg-red-50 text-red-700"
            }`}
          >
            {product.stockQuantity > 0
              ? `${product.stockQuantity} in stock`
              : "Stock status unavailable"}
          </span>
        </div>
        <h1 className="font-display text-2xl font-bold">{product.name}</h1>
        {product.shopName && (
          <p className="mt-1 text-xs text-neutral-500">
            Sold by <span className="font-semibold text-neutral-700">{product.shopName}</span>
          </p>
        )}
        <div className="mt-5">
          {product.discountPrice != null &&
            product.discountPrice < product.price && (
              <p className="text-sm text-neutral-400 line-through">
                UGX {product.price.toLocaleString()}
              </p>
            )}
          <p className="text-2xl font-bold">
            UGX {finalPrice(product).toLocaleString()}
            {pricePackLabel(product) && (
              <span className="text-sm font-semibold text-neutral-500">
                {pricePackLabel(product)}
              </span>
            )}
          </p>
        </div>
        {orderUnitLabel(product) && (
          <p className="mt-2 text-sm font-semibold text-neutral-700">
            {orderUnitLabel(product)}
          </p>
        )}
        {product.description && (
          <p className="mt-5 text-sm leading-relaxed text-neutral-600">
            {product.description}
          </p>
        )}
        <div className="mt-auto pt-7">
          <div className="mb-3 flex items-center justify-between rounded-xl bg-neutral-50 p-3">
            <span className="text-sm font-semibold">Quantity</span>
            <div className="flex items-center overflow-hidden rounded-lg border bg-white">
              <button
                type="button"
                className="h-9 w-9 text-lg hover:bg-neutral-100"
                onClick={() =>
                  setQuantity((q) => adjustOrderQuantity(product, q, -1))
                }
              >
                −
              </button>
              <span className="min-w-[2.5rem] px-1 text-center text-sm font-bold">
                {quantity}
              </span>
              <button
                type="button"
                className="h-9 w-9 text-lg hover:bg-neutral-100"
                onClick={() =>
                  setQuantity((q) => adjustOrderQuantity(product, q, 1))
                }
              >
                +
              </button>
            </div>
          </div>
          {minOrderQuantity(product) > 1 && (
            <p className="mb-3 text-[11px] text-neutral-500">
              {product.orderUnit === "carton" || product.orderUnit === "dozen"
                ? `Sold in packs of ${minOrderQuantity(product)}. Plus adds another pack and the pack price.`
                : `Minimum order ${minOrderQuantity(product)}. You can increase by 1 and cannot go below this.`}
            </p>
          )}
          <button
            type="button"
            className="btn-primary w-full py-3"
            onClick={() => {
              const ok = addItem(product, quantity);
              if (ok) {
                setMsg(`${quantity} × ${product.name} added to cart`);
                setShowShopConflict(false);
              } else {
                setShowShopConflict(true);
              }
            }}
          >
            Add to cart · UGX {orderLineTotal(product, quantity).toLocaleString()}
          </button>
          {msg && (
            <div className="mt-3 flex items-center justify-between rounded-lg bg-green-50 p-3 text-xs text-green-800">
              <span>✓ {msg}</span>
              <Link href="/cart/" className="font-bold underline">
                View cart
              </Link>
            </div>
          )}
        </div>
      </div>
      {showShopConflict && (
        <div className="fixed inset-0 z-[70] flex items-center justify-center bg-black/55 p-4">
          <div className="w-full max-w-sm rounded-2xl bg-white p-5 shadow-2xl">
            <h2 className="font-display text-lg font-bold">Different shop</h2>
            <p className="mt-2 text-sm leading-relaxed text-neutral-600">
              Your cart already has products from {shopName ?? "another shop"}.
              China Shop Sourcing accepts one shop per order.
            </p>
            <div className="mt-5 flex gap-2">
              <button
                type="button"
                className="flex-1 rounded-lg border py-2.5 text-sm font-semibold"
                onClick={() => setShowShopConflict(false)}
              >
                Keep cart
              </button>
              <button
                type="button"
                className="btn-primary flex-1"
                onClick={() => {
                  replaceWith(product, quantity);
                  setShowShopConflict(false);
                  setMsg(`${quantity} × ${product.name} added to cart`);
                }}
              >
                Clear & add
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

export default function ProductPage() {
  return (
    <Suspense fallback={<p className="text-sm">Loading…</p>}>
      <ProductDetailInner />
    </Suspense>
  );
}
