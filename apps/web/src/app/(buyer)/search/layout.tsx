"use client";

import { BuyerAuthLayout } from "@/components/BuyerAuthLayout";

export default function SearchLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return <BuyerAuthLayout>{children}</BuyerAuthLayout>;
}
