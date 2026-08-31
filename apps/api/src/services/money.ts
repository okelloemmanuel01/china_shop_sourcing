export const ADMIN_WALLET_RATE = 0.08;
export const SELLER_SALE_RATE = 0.9;

export const MAX_WITHDRAWAL = 5_000_000;

export const WITHDRAWAL_FEE_TIERS = [
  { min: 500, max: 60_000, fee: 800 },
  { min: 60_001, max: 500_000, fee: 2_000 },
  { min: 500_001, max: 1_000_000, fee: 5_000 },
  { min: 1_000_001, max: 5_000_000, fee: 10_000 },
] as const;

export function withdrawalFeeFor(amount: number): number {
  const requested = Math.round(Number(amount) || 0);
  if (requested <= 0) return 0;
  if (requested <= 60_000) return 800;
  if (requested <= 500_000) return 2_000;
  if (requested <= 1_000_000) return 5_000;
  if (requested <= 5_000_000) return 10_000;
  return 0;
}

export function withdrawalFeeParts(amount: number) {
  const requested = Math.round(Number(amount) || 0);
  const maxExceeded = requested > MAX_WITHDRAWAL;
  const fee = maxExceeded ? 0 : withdrawalFeeFor(requested);
  return { requested, fee, netAmount: requested - fee, maxExceeded };
}
