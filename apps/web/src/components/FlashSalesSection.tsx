"use client";

import { useEffect, useState } from "react";
import type { Product } from "@pikup/shared";
import { finalPrice } from "@pikup/shared";
import { AuthLink } from "@/components/AuthLink";
import { OrderUnitLine } from "@/components/ProductCard";
import { catalogImageUrl } from "@/lib/productImage";

function formatCountdown(ms: number) {
  const h = Math.floor(ms / 3600000);
  const m = Math.floor((ms % 3600000) / 60000);
  const s = Math.floor((ms % 60000) / 1000);
  return `${h}h : ${m}m : ${s}s`;
}

export function FlashSalesSection({ products }: { products: Product[] }) {
  const [left, setLeft] = useState(0);

  useEffect(() => {
    const tick = () => {
      const now = new Date();
      const end = new Date(now);
      end.setHours(24, 0, 0, 0);
      setLeft(end.getTime() - now.getTime());
    };
    tick();
    const t = setInterval(tick, 1000);
    return () => clearInterval(t);
  }, []);

  if (!products.length) return null;

  const display = products.slice(0, 6);

  return (
    <section className="mb-6 overflow-hidden rounded-xl bg-white shadow-card">
      <div className="flex items-center gap-2 bg-flash px-3 py-2.5 text-white">
        <span className="text-lg">⚡</span>
        <span className="text-sm font-bold">Flash Sales</span>
        <span className="ml-auto text-[10px] sm:text-xs">
          Time Left: {formatCountdown(left)}
        </span>
        <AuthLink href="/flash-sales/" className="text-[10px] underline sm:text-xs">
          See All
        </AuthLink>
      </div>
      <div className="grid grid-cols-3 gap-2 p-2.5 sm:grid-cols-4 lg:grid-cols-6">
        {display.map((p) => (
          <AuthLink
            key={p.id}
            href={`/product/?id=${p.id}`}
            className="group overflow-hidden rounded-lg border border-neutral-100 transition hover:-translate-y-0.5 hover:shadow-md"
          >
            {p.image ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={catalogImageUrl(p.image, 280)}
                alt={p.name}
                loading="lazy"
                decoding="async"
                className="aspect-square w-full object-cover transition group-hover:scale-105"
              />
            ) : (
              <div className="flex aspect-square items-center justify-center bg-neutral-100 text-xs text-neutral-400">
                —
              </div>
            )}
            <div className="p-1.5">
              <p className="line-clamp-2 text-[10px] font-semibold leading-tight">
                {p.name}
              </p>
              <p className="text-[9px] text-neutral-400 line-through">
                UGX {p.price.toLocaleString()}
              </p>
              <p className="text-[11px] font-bold text-sale">
                UGX {finalPrice(p).toLocaleString()}
              </p>
              <OrderUnitLine product={p} />
            </div>
          </AuthLink>
        ))}
      </div>
    </section>
  );
}
