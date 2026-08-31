"use client";

import { useEffect, useMemo, useState } from "react";
import type { Product } from "@pikup/shared";
import { ProductCard } from "@/components/ProductCard";
import { subscribeProducts } from "@/lib/firestore";

export default function SearchPage() {
  const [products, setProducts] = useState<Product[]>([]);
  const [q, setQ] = useState("");

  useEffect(() => subscribeProducts(setProducts), []);

  const results = useMemo(() => {
    const term = q.trim().toLowerCase();
    if (!term) return [];
    return products.filter(
      (p) =>
        p.name.toLowerCase().includes(term) ||
        p.categoryName?.toLowerCase().includes(term),
    );
  }, [products, q]);

  return (
    <div>
      <input
        className="input mb-4"
        placeholder="Search products…"
        value={q}
        onChange={(e) => setQ(e.target.value)}
      />
      {!q.trim() ? (
        <p className="text-center text-sm text-neutral-500">Type to search</p>
      ) : (
        <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 md:grid-cols-4">
          {results.map((p) => (
            <ProductCard key={p.id} product={p} />
          ))}
        </div>
      )}
    </div>
  );
}
