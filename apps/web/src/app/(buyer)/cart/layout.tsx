"use client";

import { BuyerAuthLayout } from "@/components/BuyerAuthLayout";

export default function CartLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return <BuyerAuthLayout>{children}</BuyerAuthLayout>;
}
