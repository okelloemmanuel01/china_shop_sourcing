"use client";

import { AuthGuard } from "@/components/AuthGuard";
import { SellerShell } from "@/components/SellerShell";

export default function SellerLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <AuthGuard roles={["seller"]} loginPath="/login/">
      <SellerShell>{children}</SellerShell>
    </AuthGuard>
  );
}
