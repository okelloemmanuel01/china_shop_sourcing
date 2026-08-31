import { BuyerShell } from "@/components/BuyerShell";

export default function BuyerLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return <BuyerShell>{children}</BuyerShell>;
}
