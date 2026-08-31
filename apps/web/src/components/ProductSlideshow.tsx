"use client";

import { useEffect, useState } from "react";
import type { Product } from "@pikup/shared";
import { finalPrice } from "@pikup/shared";
import { AuthLink } from "@/components/AuthLink";
import { OrderUnitLine } from "@/components/ProductCard";
import { catalogImageUrl } from "@/lib/productImage";

export function ProductSlideshow({ products }: { products: Product[] }) {
  const slides = products.filter(Boolean);
  const [idx, setIdx] = useState(0);

  useEffect(() => {
    setIdx((i) => (slides.length ? i % slides.length : 0));
  }, [slides.length]);

  useEffect(() => {
    if (slides.length <= 1) return;
    const t = setInterval(
      () => setIdx((i) => (i + 1) % slides.length),
      4000,
    );
    return () => clearInterval(t);
  }, [slides.length]);

  if (!slides.length) return null;

  const p = slides[idx] ?? slides[0];
  if (!p) return null;

  return (
    <div className="relative overflow-hidden rounded-xl bg-neutral-900">
      {p.image ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          src={catalogImageUrl(p.image, 900)}
          alt={p.name}
          loading="eager"
          fetchPriority="high"
          decoding="async"
          className="h-52 w-full object-cover opacity-90 transition-opacity md:h-72"
        />
      ) : (
        <div className="flex h-52 items-center justify-center bg-neutral-800 text-neutral-500 md:h-72">
          No image
        </div>
      )}
      <div className="absolute inset-0 bg-gradient-to-t from-black/70 via-black/20 to-transparent" />
      <AuthLink
        href={`/product/?id=${p.id}`}
        className="absolute inset-0 z-10"
      >
        <span className="sr-only">View {p.name}</span>
      </AuthLink>
      <div className="pointer-events-none absolute inset-x-0 bottom-0 z-20 p-4 text-white">
        <p className="text-[10px] font-semibold uppercase tracking-wider text-white/80">
          {p.isFlashSale ? "Flash Sale on China Shop Sourcing" : "Featured on China Shop Sourcing"}
        </p>
        <h2 className="font-display mt-1 text-lg font-bold leading-tight">{p.name}</h2>
        <div className="mt-2 flex items-center gap-2">
          <span className="text-sm font-bold">
            UGX {finalPrice(p).toLocaleString()}
          </span>
          {p.discountPrice != null && p.discountPrice < p.price && (
            <span className="text-xs text-white/60 line-through">
              UGX {p.price.toLocaleString()}
            </span>
          )}
        </div>
        <OrderUnitLine
          product={p}
          className="mt-1 text-[10px] font-semibold text-white/85"
        />
        <AuthLink href={`/product/?id=${p.id}`} className="btn-flash pointer-events-auto relative mt-3 inline-block">
          Shop Now
        </AuthLink>
      </div>
      {slides.length > 1 && (
        <>
          <button
            type="button"
            aria-label="Previous product"
            onClick={() =>
              setIdx((i) => (i - 1 + slides.length) % slides.length)
            }
            className="absolute left-3 top-1/2 z-20 hidden h-9 w-9 -translate-y-1/2 rounded-full bg-black/40 text-white backdrop-blur transition hover:bg-black/70 sm:block"
          >
            ‹
          </button>
          <button
            type="button"
            aria-label="Next product"
            onClick={() => setIdx((i) => (i + 1) % slides.length)}
            className="absolute right-3 top-1/2 z-20 hidden h-9 w-9 -translate-y-1/2 rounded-full bg-black/40 text-white backdrop-blur transition hover:bg-black/70 sm:block"
          >
            ›
          </button>
          <div className="absolute bottom-3 right-3 flex gap-1">
            {slides.map((_, i) => (
              <button
                type="button"
                aria-label={`Show slide ${i + 1}`}
                onClick={() => setIdx(i)}
                key={i}
                className={`h-1.5 rounded-full transition-all ${
                  i === idx ? "w-4 bg-flash" : "w-1.5 bg-white/40"
                }`}
              />
            ))}
          </div>
        </>
      )}
    </div>
  );
}
