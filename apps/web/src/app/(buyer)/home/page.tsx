"use client";

import { useEffect, useMemo, useState } from "react";
import type { Product } from "@pikup/shared";
import { FlashSalesSection } from "@/components/FlashSalesSection";
import { ProductSlideshow } from "@/components/ProductSlideshow";
import { CategoryRow } from "@/components/ProductCard";
import {
  flashSaleProducts,
  productsByCategory,
  subscribeProducts,
} from "@/lib/firestore";

export default function HomePage() {
  const [products, setProducts] = useState<Product[]>([]);
  const [loaded, setLoaded] = useState(false);

  useEffect(() => {
    return subscribeProducts((list) => {
      setProducts(list);
      setLoaded(true);
    });
  }, []);

  const flash = useMemo(() => flashSaleProducts(products), [products]);
  const grouped = useMemo(() => productsByCategory(products), [products]);
  const slideshow = useMemo(() => {
    const source = flash.length ? flash : products.slice(0, 8);
    return source.filter((p) => p && p.id);
  }, [flash, products]);

  return (
    <div className="space-y-2">
      <section className="mb-4 grid gap-3 lg:grid-cols-[minmax(0,2fr)_minmax(240px,1fr)]">
        <ProductSlideshow products={slideshow} />
        <div className="hidden rounded-xl bg-black p-5 text-white lg:flex lg:flex-col lg:justify-between">
          <div>
            <p className="text-xs font-semibold uppercase tracking-[0.2em] text-white/55">
              China Shop Sourcing
            </p>
            <h1 className="mt-3 font-display text-3xl font-bold leading-tight">
              Everything you need, delivered.
            </h1>
            <p className="mt-3 text-sm leading-relaxed text-white/65">
              Discover products from trusted local sellers and track every
              order from checkout to your door.
            </p>
          </div>
          <div className="mt-6 grid grid-cols-2 gap-2 text-center">
            <div className="rounded-lg bg-white/10 p-3">
              <p className="text-xl font-bold">{products.length}</p>
              <p className="text-[10px] text-white/60">Products</p>
            </div>
            <div className="rounded-lg bg-white/10 p-3">
              <p className="text-xl font-bold">{grouped.size}</p>
              <p className="text-[10px] text-white/60">Categories</p>
            </div>
          </div>
        </div>
      </section>
      <FlashSalesSection products={flash} />
      <div className="flex items-end justify-between pb-2 pt-2">
        <div>
          <p className="text-[10px] font-semibold uppercase tracking-widest text-neutral-400">
            Browse the catalog
          </p>
          <h2 className="font-display text-xl font-bold">Shop by Category</h2>
        </div>
      </div>
      {Array.from(grouped.entries()).map(([name, list]) => (
        <CategoryRow key={name} name={name} products={list} />
      ))}
      {!loaded && (
        <p className="py-8 text-center text-sm text-neutral-500">
          Loading products…
        </p>
      )}
      {loaded && !products.length && (
        <p className="py-8 text-center text-sm text-neutral-500">
          No products to show right now. Please check back soon.
        </p>
      )}
    </div>
  );
}
