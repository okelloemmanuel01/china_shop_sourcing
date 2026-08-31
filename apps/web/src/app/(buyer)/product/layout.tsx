"use client";

import { BuyerAuthLayout } from "@/components/BuyerAuthLayout";

export default function ProductLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return <BuyerAuthLayout>{children}</BuyerAuthLayout>;
}
