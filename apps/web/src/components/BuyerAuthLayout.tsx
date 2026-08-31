"use client";

import { AuthGuard } from "@/components/AuthGuard";

/** Buyer pages that need an account. Home stays public for browsing. */
export function BuyerAuthLayout({ children }: { children: React.ReactNode }) {
  return <AuthGuard mode="prompt">{children}</AuthGuard>;
}
