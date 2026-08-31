"use client";

import { BuyerAuthLayout } from "@/components/BuyerAuthLayout";

export default function FlashSalesLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return <BuyerAuthLayout>{children}</BuyerAuthLayout>;
}
