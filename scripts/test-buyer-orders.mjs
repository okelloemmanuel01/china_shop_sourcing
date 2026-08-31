import assert from "node:assert/strict";

const BUYER_ACCOUNT_PREFIXES = ["/orders", "/cart", "/checkout", "/wallet"];

function normalizeAppPath(path) {
  if (!path || path === "/") return "/";
  const withoutQuery = path.split("?")[0].split("#")[0];
  if (withoutQuery.endsWith("/")) return withoutQuery;
  return `${withoutQuery}/`;
}

function isBuyerAccountPath(path) {
  if (!path) return false;
  const normalized = normalizeAppPath(path);
  return BUYER_ACCOUNT_PREFIXES.some(
    (prefix) =>
      normalized === `${prefix}/` || normalized.startsWith(`${prefix}/`),
  );
}

function isAuthEntryPath(path) {
  if (!path) return false;
  const normalized = normalizeAppPath(path);
  return normalized === "/login/" || normalized === "/register/";
}

function sameUserId(left, right) {
  if (left == null || right == null) return false;
  const a = Number(left);
  const b = Number(right);
  return Number.isFinite(a) && Number.isFinite(b) && a === b;
}

function samePhone(left, right) {
  const a = (left ?? "").replace(/\D/g, "").slice(-9);
  const b = (right ?? "").replace(/\D/g, "").slice(-9);
  return a.length >= 9 && a === b;
}

function orderBelongsToBuyer(order, filter) {
  const buyerId = filter.userId != null ? Number(filter.userId) : 0;
  if (buyerId > 0 && sameUserId(order.userId, buyerId)) return true;
  if (filter.phone && samePhone(order.phone, filter.phone)) return true;
  if (buyerId <= 0 && filter.phone) return samePhone(order.phone, filter.phone);
  return false;
}

function destinationAfterSignIn(profile, nextPath) {
  const home =
    profile.role === "seller"
      ? "/seller/"
      : profile.role === "admin"
        ? "/admin/"
        : "/home/";

  if (nextPath && !isAuthEntryPath(nextPath)) {
    if (isBuyerAccountPath(nextPath)) {
      return normalizeAppPath(nextPath);
    }
    if (profile.role === "user" && !profile.shopName) {
      return normalizeAppPath(nextPath);
    }
  }
  return home;
}

function test(name, fn) {
  fn();
  console.log(`ok ${name}`);
}

test("normalizeAppPath adds trailing slash", () => {
  assert.equal(normalizeAppPath("/orders"), "/orders/");
  assert.equal(normalizeAppPath("/orders?tab=1"), "/orders/");
});

test("isBuyerAccountPath accepts buyer routes", () => {
  assert.equal(isBuyerAccountPath("/orders"), true);
  assert.equal(isBuyerAccountPath("/orders/"), true);
  assert.equal(isBuyerAccountPath("/cart/"), true);
  assert.equal(isBuyerAccountPath("/checkout/"), true);
  assert.equal(isBuyerAccountPath("/wallet/"), true);
  assert.equal(isBuyerAccountPath("/seller/"), false);
  assert.equal(isBuyerAccountPath("/home/"), false);
});

test("isAuthEntryPath blocks login/register", () => {
  assert.equal(isAuthEntryPath("/login"), true);
  assert.equal(isAuthEntryPath("/register/"), true);
  assert.equal(isAuthEntryPath("/orders/"), false);
});

test("sameUserId matches numeric ids", () => {
  assert.equal(sameUserId(12, 12), true);
  assert.equal(sameUserId(12, 13), false);
  assert.equal(sameUserId(undefined, 12), false);
});

test("samePhone matches last 9 digits", () => {
  assert.equal(samePhone("+256700123456", "0700123456"), true);
  assert.equal(samePhone("700123456", "0700123456"), true);
  assert.equal(samePhone("700123456", "700123457"), false);
});

test("orderBelongsToBuyer matches user id", () => {
  assert.equal(
    orderBelongsToBuyer({ userId: 5, phone: "+256700111222" }, { userId: 5 }),
    true,
  );
});

test("orderBelongsToBuyer matches phone-only filter", () => {
  assert.equal(
    orderBelongsToBuyer(
      { userId: 9, phone: "+256700111222" },
      { phone: "0700111222" },
    ),
    true,
  );
});

test("orderBelongsToBuyer matches phone when user id differs", () => {
  assert.equal(
    orderBelongsToBuyer(
      { userId: 9, phone: "+256700111222" },
      { userId: 5, phone: "0700111222" },
    ),
    true,
  );
});

test("orderBelongsToBuyer rejects unrelated orders", () => {
  assert.equal(
    orderBelongsToBuyer(
      { userId: 9, phone: "+256700111222" },
      { userId: 5, phone: "0700999888" },
    ),
    false,
  );
});

test("orderBelongsToBuyer matches legacy rows by phone", () => {
  assert.equal(
    orderBelongsToBuyer(
      { userId: 0, phone: "+256700111222" },
      { userId: 5, phone: "0700111222" },
    ),
    true,
  );
});

test("seller signing in from orders stays on orders", () => {
  assert.equal(
    destinationAfterSignIn({ role: "seller" }, "/orders/"),
    "/orders/",
  );
});

test("seller without next path goes to seller home", () => {
  assert.equal(destinationAfterSignIn({ role: "seller" }), "/seller/");
});

test("buyer with product path keeps product path", () => {
  assert.equal(
    destinationAfterSignIn({ role: "user" }, "/products/shoes/"),
    "/products/shoes/",
  );
});

test("seller redirected from login goes to seller home", () => {
  assert.equal(
    destinationAfterSignIn({ role: "seller" }, "/login/"),
    "/seller/",
  );
});

console.log("All buyer order routing tests passed.");
