"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { isSellerAwaitingApproval, useAuth } from "@/lib/auth";
import { useCart } from "@/lib/cart";
import { useSignInPrompt } from "@/lib/signInPrompt";
import { BrandLogo } from "@/components/BrandLogo";
import { NotificationBell } from "@/components/NotificationBell";

const publicLinks = [
  { href: "/home/", label: "Home", icon: "🏠", auth: false },
  { href: "/search/", label: "Search", icon: "🔍", auth: true },
  { href: "/cart/", label: "Cart", icon: "🛒", auth: true },
  { href: "/orders/", label: "Orders", icon: "📦", auth: true },
];

export function BuyerShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const { profile, firebaseUser, logout } = useAuth();
  const { count } = useCart();
  const { openSignIn } = useSignInPrompt();
  const signedIn = Boolean(firebaseUser);

  return (
    <div className="min-h-screen bg-neutral-50 pb-20">
      <header className="sticky top-0 z-40 bg-accent text-white shadow-sm">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-4 py-3">
          <BrandLogo href="/home/" onDark size="sm" />
          <nav className="hidden items-center gap-1 md:flex">
            {publicLinks.map((link) => {
              const active = pathname.startsWith(link.href);
              const className = `relative rounded-lg px-3 py-2 text-xs font-semibold transition ${
                active
                  ? "bg-white text-accent"
                  : "text-white/70 hover:bg-white/10 hover:text-white"
              }`;
              return (
                <NavItem
                  key={link.href}
                  href={link.href}
                  className={className}
                  needsAuth={link.auth}
                  signedIn={signedIn}
                  onSignIn={() => openSignIn(link.href)}
                >
                  {link.label}
                  {link.href === "/cart/" && count > 0 && (
                    <span className="absolute -right-1 -top-1 flex h-4 min-w-4 items-center justify-center rounded-full bg-flash px-1 text-[8px] text-white">
                      {count}
                    </span>
                  )}
                </NavItem>
              );
            })}
          </nav>
          <div className="flex items-center gap-2 text-xs">
            {signedIn ? (
              <>
                <span className="hidden sm:inline">
                  Hey, {profile?.name?.split(" ")[0] ?? "there"} 👋
                </span>
                {profile && <NotificationBell onDark />}
                {(profile?.role === "seller" || profile?.shopName) && (
                  <Link
                    href={isSellerAwaitingApproval(profile) ? "/pending/" : "/seller/"}
                    className="rounded-lg bg-white/15 px-2 py-1"
                  >
                    {isSellerAwaitingApproval(profile) ? "Seller status" : "Seller"}
                  </Link>
                )}
                {profile?.role === "admin" && (
                  <Link href="/admin/" className="rounded-lg bg-white/15 px-2 py-1">
                    Admin
                  </Link>
                )}
                <NavItem
                  href="/wallet/"
                  className="rounded-lg bg-white/15 px-2 py-1"
                  needsAuth
                  signedIn={signedIn}
                  onSignIn={() => openSignIn("/wallet/")}
                >
                  Wallet
                </NavItem>
                <button
                  type="button"
                  onClick={() => logout()}
                  className="rounded-lg bg-white/15 px-2 py-1"
                >
                  Logout
                </button>
              </>
            ) : (
              <button
                type="button"
                onClick={() => openSignIn()}
                className="rounded-lg bg-brand-orange px-3 py-1.5 font-semibold text-white"
              >
                Sign in
              </button>
            )}
          </div>
        </div>
      </header>
      <main className="mx-auto max-w-6xl px-3 py-4 sm:px-4 sm:py-6">{children}</main>
      <nav className="fixed bottom-3 left-1/2 z-50 flex w-[min(420px,calc(100%-24px))] -translate-x-1/2 items-center justify-around rounded-full bg-accent px-2 py-2 text-white shadow-lg md:hidden">
        {publicLinks.map((l) => {
          const active = pathname.startsWith(l.href);
          const className = `relative flex flex-col items-center rounded-full px-3 py-1 text-[10px] ${
            active ? "bg-white/15" : ""
          }`;
          return (
            <NavItem
              key={l.href}
              href={l.href}
              className={className}
              needsAuth={l.auth}
              signedIn={signedIn}
              onSignIn={() => openSignIn(l.href)}
            >
              <span className="text-base">{l.icon}</span>
              {l.label}
              {l.href === "/cart/" && count > 0 && (
                <span className="absolute -right-0.5 -top-0.5 flex h-4 w-4 items-center justify-center rounded-full bg-flash text-[9px] font-bold">
                  {count}
                </span>
              )}
            </NavItem>
          );
        })}
      </nav>
    </div>
  );
}

function NavItem({
  href,
  className,
  needsAuth,
  signedIn,
  onSignIn,
  children,
}: {
  href: string;
  className: string;
  needsAuth: boolean;
  signedIn: boolean;
  onSignIn: () => void;
  children: React.ReactNode;
}) {
  if (needsAuth && !signedIn) {
    return (
      <button type="button" className={className} onClick={onSignIn}>
        {children}
      </button>
    );
  }
  return (
    <Link href={href} className={className}>
      {children}
    </Link>
  );
}
