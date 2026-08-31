"use client";

import { BuyerAuthLayout } from "@/components/BuyerAuthLayout";

export default function CheckoutLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return <BuyerAuthLayout>{children}</BuyerAuthLayout>;
}
