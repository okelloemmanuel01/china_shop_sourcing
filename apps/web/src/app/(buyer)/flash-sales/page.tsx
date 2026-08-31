"use client";

import { useEffect, useMemo, useState } from "react";
import type { Product } from "@pikup/shared";
import { ProductCard } from "@/components/ProductCard";
import { flashSaleProducts, subscribeProducts } from "@/lib/firestore";

export default function FlashSalesPage() {
  const [products, setProducts] = useState<Product[]>([]);

  useEffect(() => subscribeProducts(setProducts), []);

  const flash = useMemo(() => flashSaleProducts(products), [products]);

  return (
    <div>
      <h1 className="mb-3 font-display text-lg font-bold">Flash Sales</h1>
      <div className="grid grid-cols-3 gap-2 sm:grid-cols-4 md:grid-cols-5">
        {flash.map((p) => (
          <ProductCard key={p.id} product={p} />
        ))}
      </div>
    </div>
  );
}
