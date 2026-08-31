"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { BrandLogo } from "@/components/BrandLogo";
import { NotificationBell } from "@/components/NotificationBell";
import { useAuth } from "@/lib/auth";

const links = [
  { href: "/seller/", label: "Dashboard" },
  { href: "/seller/products/", label: "Products" },
  { href: "/seller/orders/", label: "Orders" },
  { href: "/seller/wallet/", label: "Wallet" },
  { href: "/seller/sales/", label: "Sales" },
  { href: "/seller/settings/", label: "Shop" },
];

export function SellerShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const { profile, logout } = useAuth();

  return (
    <div className="min-h-screen bg-neutral-50">
      <header className="border-b bg-white">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-4 py-3">
          <div>
            <BrandLogo href="/seller/" size="sm" />
            <p className="mt-0.5 text-xs text-neutral-500">
              Seller · {profile?.name}
            </p>
          </div>
          <div className="flex items-center gap-2">
            <NotificationBell />
            <button type="button" onClick={() => logout()} className="text-xs text-neutral-600">
              Logout
            </button>
          </div>
        </div>
        <nav className="mx-auto flex max-w-6xl gap-1 overflow-x-auto px-2 pb-2">
          {links.map((l) => (
            <Link
              key={l.href}
              href={l.href}
              className={`whitespace-nowrap rounded-lg px-3 py-1.5 text-xs font-medium ${
                pathname.startsWith(l.href)
                  ? "bg-accent text-white"
                  : "bg-neutral-100 text-neutral-700"
              }`}
            >
              {l.label}
            </Link>
          ))}
        </nav>
      </header>
      <main className="mx-auto max-w-6xl px-4 py-4">{children}</main>
    </div>
  );
}
