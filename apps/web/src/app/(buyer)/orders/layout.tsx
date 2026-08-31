"use client";

import { BuyerAuthLayout } from "@/components/BuyerAuthLayout";

export default function OrdersLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return <BuyerAuthLayout>{children}</BuyerAuthLayout>;
}
