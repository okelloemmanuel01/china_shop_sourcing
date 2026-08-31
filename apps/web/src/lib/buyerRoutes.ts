const BUYER_ACCOUNT_PREFIXES = ["/orders", "/cart", "/checkout", "/wallet"];

export function normalizeAppPath(path: string): string {
  if (!path || path === "/") return "/";
  const withoutQuery = path.split("?")[0].split("#")[0];
  if (withoutQuery.endsWith("/")) return withoutQuery;
  return `${withoutQuery}/`;
}

export function isBuyerAccountPath(path?: string | null): boolean {
  if (!path) return false;
  const normalized = normalizeAppPath(path);
  return BUYER_ACCOUNT_PREFIXES.some(
    (prefix) =>
      normalized === `${prefix}/` || normalized.startsWith(`${prefix}/`),
  );
}

export function isAuthEntryPath(path?: string | null): boolean {
  if (!path) return false;
  const normalized = normalizeAppPath(path);
  return normalized === "/login/" || normalized === "/register/";
}
