"use client";

import { AuthLink } from "@/components/AuthLink";
import type { Product } from "@pikup/shared";
import { finalPrice, orderUnitLabel, pricePackLabel } from "@pikup/shared";
import { catalogImageUrl } from "@/lib/productImage";

export function OrderUnitLine({
  product,
  className = "mt-0.5 text-[9px] font-semibold text-neutral-500",
}: {
  product: Product;
  className?: string;
}) {
  const label = orderUnitLabel(product);
  if (!label) return null;
  return <p className={className}>{label}</p>;
}

export function ProductCard({ product }: { product: Product }) {
  return (
    <AuthLink
      href={`/product/?id=${product.id}`}
      className="group card block w-full min-w-0 overflow-hidden border border-transparent transition duration-200 hover:-translate-y-1 hover:border-neutral-200 hover:shadow-lg"
    >
      <div className="relative aspect-square overflow-hidden bg-neutral-100">
        {product.image ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img
            src={catalogImageUrl(product.image, 360)}
            alt={product.name}
            loading="lazy"
            decoding="async"
            className="h-full w-full object-cover transition duration-300 group-hover:scale-105"
          />
        ) : (
          <div className="flex h-full items-center justify-center text-2xl text-neutral-300">
            ◇
          </div>
        )}
        {product.discountPrice != null &&
          product.discountPrice < product.price && (
            <span className="absolute left-1.5 top-1.5 rounded-full bg-flash px-1.5 py-0.5 text-[9px] font-bold text-white">
              {Math.round(
                ((product.price - product.discountPrice) / product.price) * 100,
              )}
              % OFF
            </span>
          )}
        <span className="absolute inset-x-2 bottom-2 translate-y-8 rounded-lg bg-black/85 py-1.5 text-center text-[10px] font-semibold text-white opacity-0 transition group-hover:translate-y-0 group-hover:opacity-100">
          View product
        </span>
      </div>
      <div className="p-2">
        <p className="line-clamp-2 min-h-7 text-[11px] font-semibold leading-tight sm:text-xs">
          {product.name}
        </p>
        {product.shopName && (
          <p className="mt-1 truncate text-[9px] text-neutral-400">
            {product.shopName}
          </p>
        )}
        <p className="mt-1 text-[11px] font-bold sm:text-xs">
          UGX {finalPrice(product).toLocaleString()}
          {pricePackLabel(product) && (
            <span className="font-semibold text-neutral-500">
              {pricePackLabel(product)}
            </span>
          )}
        </p>
        {product.discountPrice != null &&
          product.discountPrice < product.price && (
            <p className="text-[9px] text-neutral-400 line-through">
              UGX {product.price.toLocaleString()}
            </p>
          )}
        <OrderUnitLine product={product} />
      </div>
    </AuthLink>
  );
}

export function CategoryRow({
  name,
  products,
}: {
  name: string;
  products: Product[];
}) {
  if (!products.length) return null;
  return (
    <section className="mb-6">
      <div className="mb-3 flex items-center justify-between">
        <h3 className="text-base font-bold">{name}</h3>
        <span className="text-[11px] text-neutral-400">
          {products.length} product{products.length === 1 ? "" : "s"}
        </span>
      </div>
      <div className="grid grid-cols-3 gap-2.5 sm:grid-cols-4 md:grid-cols-5 lg:grid-cols-6">
        {products.map((p) => (
          <ProductCard key={p.id} product={p} />
        ))}
      </div>
    </section>
  );
}
