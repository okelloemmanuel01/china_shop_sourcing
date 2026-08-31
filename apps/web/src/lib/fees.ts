export const MAX_WITHDRAWAL = 5_000_000;

export const WITHDRAWAL_FEE_SUMMARY =
  "UGX 800 (500–60,000), UGX 2,000 (60,001–500,000), UGX 5,000 (500,001–1,000,000), UGX 10,000 (1,000,001–5,000,000)";

export function withdrawalFeeFor(amount: number): number {
  const requested = Math.round(Number(amount) || 0);
  if (requested <= 0) return 0;
  if (requested <= 60_000) return 800;
  if (requested <= 500_000) return 2_000;
  if (requested <= 1_000_000) return 5_000;
  if (requested <= 5_000_000) return 10_000;
  return 0;
}

export function withdrawalBreakdown(amount: string | number) {
  const requested = Math.max(
    0,
    Math.round(Number(String(amount).replace(/,/g, "")) || 0),
  );
  const maxExceeded = requested > MAX_WITHDRAWAL;
  const fee = maxExceeded ? 0 : withdrawalFeeFor(requested);
  return { requested, fee, net: requested - fee, maxExceeded };
}
