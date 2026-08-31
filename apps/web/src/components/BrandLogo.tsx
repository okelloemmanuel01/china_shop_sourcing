"use client";

import Image from "next/image";
import Link from "next/link";

type BrandLogoProps = {
  href?: string;
  /** Full lockup vs icon-only */
  variant?: "full" | "mark";
  className?: string;
  /** Invert to white for dark headers */
  onDark?: boolean;
  size?: "sm" | "md" | "lg";
};

const sizes = {
  sm: { mark: 36, full: 40, text: "text-[13px]", sub: "text-[10px]" },
  md: { mark: 48, full: 56, text: "text-lg", sub: "text-xs" },
  lg: { mark: 72, full: 88, text: "text-2xl", sub: "text-sm" },
};

export function BrandLogo({
  href = "/home/",
  variant = "full",
  className = "",
  onDark = false,
  size = "md",
}: BrandLogoProps) {
  const s = sizes[size];
  const markPx = variant === "mark" ? s.mark : Math.round(s.full * 0.85);
  const mark = (
    <span
      className={`inline-flex items-center justify-center overflow-hidden rounded-full bg-white ${
        onDark ? "ring-1 ring-white/20" : ""
      }`}
    >
      <Image
        src="/logo-192.png"
        alt={variant === "mark" ? "China Shop Sourcing" : ""}
        width={markPx}
        height={markPx}
        className="object-contain"
        priority={size === "lg"}
      />
    </span>
  );

  const content =
    variant === "mark" ? (
      mark
    ) : (
      <span className="flex items-center gap-2">
        {mark}
        <span className="flex flex-col leading-none">
          <span
            className={`font-display font-bold tracking-tight ${s.text} ${
              onDark ? "text-white" : "text-accent"
            }`}
          >
            China Shop
          </span>
          <span
            className={`mt-0.5 font-display font-bold uppercase tracking-[0.14em] text-black ${s.sub}`}
          >
            Sourcing
          </span>
        </span>
      </span>
    );

  if (!href) {
    return <span className={className}>{content}</span>;
  }

  return (
    <Link href={href} className={`inline-flex items-center ${className}`}>
      {content}
    </Link>
  );
}
