"use client";

import Link from "next/link";
import {
  adjustOrderQuantity,
  isPackPriced,
  orderLineTotal,
  orderUnitLabel,
  packCount,
  pricePackLabel,
} from "@pikup/shared";
import { useAuth } from "@/lib/auth";
import { useCart } from "@/lib/cart";
import { useSignInPrompt } from "@/lib/signInPrompt";
import { catalogImageUrl } from "@/lib/productImage";

export default function CartPage() {
  const { items, total, updateQty, removeItem, clear, shopName } = useCart();
  const { firebaseUser } = useAuth();
  const { openSignIn } = useSignInPrompt();

  if (!items.length) {
    return (
      <div className="py-12 text-center">
        <p className="text-sm text-neutral-500">Your cart is empty</p>
        <Link href="/home/" className="btn-primary mt-4 inline-block">
          Continue shopping
        </Link>
      </div>
    );
  }

  return (
    <div>
      <div className="mb-5 flex items-end justify-between">
        <div>
          <p className="text-[10px] font-semibold uppercase tracking-widest text-neutral-400">
            One shop per order
          </p>
          <h1 className="font-display text-2xl font-bold">Shopping Cart</h1>
          {shopName && (
            <p className="mt-1 text-xs text-neutral-500">
              Fulfilled by <span className="font-semibold">{shopName}</span>
            </p>
          )}
        </div>
        <button
          type="button"
          onClick={clear}
          className="text-xs text-red-600 hover:underline"
        >
          Clear cart
        </button>
      </div>
      <div className="grid gap-5 lg:grid-cols-[minmax(0,1.6fr)_minmax(280px,0.7fr)]">
        <ul className="space-y-3">
          {items.map(({ product, quantity }) => (
            <li
              key={product.id}
              className="card flex gap-3 border border-transparent p-3 transition hover:border-neutral-200 sm:p-4"
            >
            {product.image && (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={catalogImageUrl(product.image, 200)}
                alt={product.name}
                loading="lazy"
                decoding="async"
                className="h-20 w-20 rounded-xl object-cover sm:h-24 sm:w-24"
              />
            )}
            <div className="min-w-0 flex-1">
              <p className="line-clamp-2 text-sm font-semibold">{product.name}</p>
              <p className="mt-1 text-sm font-bold">
                UGX {orderLineTotal(product, quantity).toLocaleString()}
              </p>
              {orderUnitLabel(product) && (
                <p className="text-[10px] font-semibold text-neutral-500">
                  {orderUnitLabel(product)}
                  {isPackPriced(product)
                    ? ` · ${packCount(product, quantity)} pack${packCount(product, quantity) === 1 ? "" : "s"}`
                    : ""}
                  {pricePackLabel(product) ?? ""}
                </p>
              )}
              <div className="mt-2 flex items-center gap-2">
                <div className="flex items-center overflow-hidden rounded-lg border">
                  <button
                  type="button"
                  className="h-8 w-8 text-sm hover:bg-neutral-100"
                  onClick={() =>
                    updateQty(
                      product.id,
                      adjustOrderQuantity(product, quantity, -1),
                    )
                  }
                >
                  −
                  </button>
                  <span className="min-w-[2rem] px-1 text-center text-sm font-bold">
                    {quantity}
                  </span>
                  <button
                  type="button"
                  className="h-8 w-8 text-sm hover:bg-neutral-100"
                  onClick={() =>
                    updateQty(
                      product.id,
                      adjustOrderQuantity(product, quantity, 1),
                    )
                  }
                >
                  +
                  </button>
                </div>
                <button
                  type="button"
                  className="ml-auto text-xs text-red-600"
                  onClick={() => removeItem(product.id)}
                >
                  Remove
                </button>
              </div>
            </div>
            </li>
          ))}
        </ul>
        <aside className="h-fit rounded-2xl bg-black p-5 text-white lg:sticky lg:top-5">
          <h2 className="font-display text-lg font-bold">Order summary</h2>
          <div className="mt-5 space-y-3 text-sm">
            <p className="flex justify-between text-white/65">
              <span>Subtotal ({items.length} items)</span>
              <span>UGX {total.toLocaleString()}</span>
            </p>
            <p className="flex justify-between text-base font-bold">
              <span>Total</span>
              <span>UGX {total.toLocaleString()}</span>
            </p>
          </div>
          {firebaseUser ? (
            <Link
              href="/checkout/"
              className="mt-5 block rounded-xl bg-white py-3 text-center text-sm font-bold text-black transition hover:bg-neutral-100"
            >
              Continue to checkout →
            </Link>
          ) : (
            <button
              type="button"
              onClick={() => openSignIn("/checkout/")}
              className="mt-5 block w-full rounded-xl bg-white py-3 text-center text-sm font-bold text-black transition hover:bg-neutral-100"
            >
              Sign in to checkout →
            </button>
          )}
          <p className="mt-3 text-center text-[10px] text-white/45">
            Delivery fee is quoted by the seller after checkout
          </p>
        </aside>
      </div>
    </div>
  );
}
