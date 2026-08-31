"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useState } from "react";
import { BrandLogo } from "@/components/BrandLogo";
import { NotificationBell } from "@/components/NotificationBell";
import { useAuth } from "@/lib/auth";
import { checkApiHealth } from "@/lib/firestore";

const links = [
  { href: "/admin/", label: "Overview", exact: true },
  { href: "/admin/approvals/", label: "Approvals", exact: false },
  { href: "/admin/shops/", label: "Shops", exact: false },
  { href: "/admin/orders/", label: "Orders", exact: false },
  { href: "/admin/users/", label: "Users", exact: false },
  { href: "/admin/wallet/", label: "Wallet", exact: false },
  { href: "/admin/withdrawals/", label: "Withdrawals", exact: false },
  { href: "/admin/settings/", label: "Settings", exact: false },
];

function linkActive(pathname: string, href: string, exact: boolean) {
  if (exact) return pathname === href || pathname === href.replace(/\/$/, "");
  return pathname.startsWith(href);
}

export function AdminShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const { logout } = useAuth();
  const [apiOk, setApiOk] = useState<boolean | null>(null);

  useEffect(() => {
    let active = true;
    const run = () => {
      checkApiHealth().then((ok) => {
        if (active) setApiOk(ok);
      });
    };
    run();
    const timer = window.setInterval(run, 15000);
    return () => {
      active = false;
      window.clearInterval(timer);
    };
  }, []);

  return (
    <div className="min-h-screen bg-neutral-100">
      <header className="bg-accent text-white">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-4 py-3">
          <div className="flex items-center gap-2">
            <BrandLogo href="/admin/" onDark size="sm" />
            <span className="text-xs font-medium text-white/80">Admin</span>
          </div>
          <div className="flex items-center gap-2">
            <NotificationBell onDark />
            <button type="button" onClick={() => logout()} className="text-xs text-white/80">
              Logout
            </button>
          </div>
        </div>
        <nav className="mx-auto flex max-w-6xl gap-1 overflow-x-auto px-3 pb-3">
          {links.map((l) => {
            const active = linkActive(pathname, l.href, l.exact);
            return (
              <Link
                key={l.href}
                href={l.href}
                className={`shrink-0 whitespace-nowrap rounded-lg px-3 py-2 text-xs font-semibold ${
                  active ? "bg-white text-accent" : "bg-white/15 text-white hover:bg-white/25"
                }`}
              >
                {l.label}
              </Link>
            );
          })}
        </nav>
      </header>
      <div className="mx-auto max-w-6xl px-4 pt-3">
        {apiOk === false && (
          <div className="rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-xs text-amber-900">
            API offline. Showing cached Firebase data when available.
            Mutations (status updates, etc.) need the live API.
          </div>
        )}
      </div>
      <main className="mx-auto max-w-6xl px-4 py-4">{children}</main>
    </div>
  );
}
