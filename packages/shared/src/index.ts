export const brand = {
  name: "China Shop Sourcing",
  shortName: "China Shop",
  tagline: "Global Procurement Solutions",
  accent: "#E53935",
  accentHover: "#C62828",
  accentSoft: "#FDECEA",
  orange: "#E06020",
  red: "#E53935",
  flashYellow: "#FFD600",
  saleBlue: "#1565C0",
  white: "#FFFFFF",
  charcoal: "#1A1A1A",
  muted: "#757575",
  background: "#FAFAFA",
  border: "#E0E0E0",
} as const;

export type UserRole = "user" | "seller" | "admin";

export type ProductOrderUnit = "moq" | "carton" | "dozen";

export interface Product {
  id: string;
  syncId?: string;
  shopId: number;
  categoryId: number;
  name: string;
  description?: string;
  price: number;
  discountPrice?: number;
  image?: string;
  stockQuantity: number;
  isPromoted: boolean;
  isFlashSale: boolean;
  shopName?: string;
  categoryName?: string;
  /** Seller packing: MOQ (per unit), carton, or dozen. Carton/dozen price is per pack. */
  orderUnit?: ProductOrderUnit;
  orderQuantity?: number;
}

export interface Shop {
  id: number;
  sellerId: number;
  name: string;
  logo?: string;
  description?: string;
  phone?: string;
  email?: string;
  isActive: boolean;
  city?: string;
  address?: string;
  latitude?: number;
  longitude?: number;
}

export interface Order {
  id: string;
  userId: number;
  totalAmount: number;
  status: string;
  deliveryAddress: string;
  deliveryArea: string;
  createdAt: string;
  shopId?: number;
  shopName?: string;
  sellerIds?: number[];
  transportFee?: number;
  deliveryFeeAmount?: number;
  deliveryFeeStatus?: string;
  courierName?: string;
  courierPhone?: string;
  courierNotes?: string;
  orderTrackingId?: string;
  deliveryTrackingId?: string;
  productTotal?: number;
  paymentMethod?: string;
  paymentStatus?: string;
  phone?: string;
  customerName?: string;
  items?: Array<{
    productId: string;
    productName: string;
    shopId: number;
    quantity: number;
    price: number;
    image?: string;
  }>;
}

export type ApprovalStatus = "pending" | "approved" | "rejected";

export interface PikUpUser {
  id?: number;
  uid?: string;
  name: string;
  email: string;
  phone?: string;
  role: UserRole;
  approvalStatus?: ApprovalStatus;
  shopName?: string;
  shopLocation?: string;
  nationalIdUrl?: string;
  registrationCertUrl?: string;
  rejectionReason?: string;
}

export function finalPrice(product: Product): number {
  if (
    product.discountPrice != null &&
    product.discountPrice > 0 &&
    product.discountPrice < product.price
  ) {
    return product.discountPrice;
  }
  return product.price;
}

export function parseOrderUnit(value: unknown): ProductOrderUnit | undefined {
  const unit = String(value ?? "")
    .trim()
    .toLowerCase();
  if (unit === "moq" || unit === "carton" || unit === "dozen") return unit;
  return undefined;
}

export function isPackPriced(
  product: Pick<Product, "orderUnit">,
): boolean {
  return product.orderUnit === "carton" || product.orderUnit === "dozen";
}

export function packSize(
  product: Pick<Product, "orderUnit" | "orderQuantity">,
): number {
  const qty = product.orderQuantity;
  if (qty != null && Number.isFinite(qty) && qty >= 1) return Math.floor(qty);
  if (product.orderUnit === "dozen") return 12;
  return 1;
}

export function orderUnitLabel(
  product: Pick<Product, "orderUnit" | "orderQuantity">,
): string | null {
  const qty = product.orderQuantity;
  if (!product.orderUnit || qty == null || qty < 1) return null;
  const amount = qty.toLocaleString();
  if (product.orderUnit === "carton") return `Carton · ${amount}`;
  if (product.orderUnit === "dozen") return `Dozen · ${amount}`;
  return `MOQ · ${amount}`;
}

export function pricePackLabel(
  product: Pick<Product, "orderUnit" | "orderQuantity">,
): string | null {
  if (product.orderUnit === "carton") {
    return ` / carton of ${packSize(product)}`;
  }
  if (product.orderUnit === "dozen") {
    return ` / dozen of ${packSize(product)}`;
  }
  return null;
}

export function minOrderQuantity(
  product: Pick<Product, "orderUnit" | "orderQuantity">,
): number {
  if (isPackPriced(product)) return packSize(product);
  const qty = product.orderQuantity;
  if (product.orderUnit === "moq" && qty != null && Number.isFinite(qty) && qty >= 1) {
    return Math.floor(qty);
  }
  return 1;
}

/** Carton/dozen jump by pack size; MOQ jumps by 1 and cannot go below the minimum. */
export function orderQuantityStep(
  product: Pick<Product, "orderUnit" | "orderQuantity">,
): number {
  return isPackPriced(product) ? packSize(product) : 1;
}

export function packCount(
  product: Pick<Product, "orderUnit" | "orderQuantity">,
  quantity: number,
): number {
  const size = packSize(product);
  if (!isPackPriced(product) || size < 1) return quantity;
  return Math.max(1, Math.round(quantity / size));
}

export function orderLineTotal(
  product: Product,
  quantity: number,
): number {
  if (isPackPriced(product)) {
    return finalPrice(product) * packCount(product, quantity);
  }
  return finalPrice(product) * quantity;
}

export function adjustOrderQuantity(
  product: Pick<Product, "orderUnit" | "orderQuantity" | "stockQuantity">,
  current: number,
  direction: 1 | -1,
): number {
  const step = orderQuantityStep(product);
  const min = minOrderQuantity(product);
  const next = current + direction * step;
  if (next < min) return min;
  const stock = product.stockQuantity;
  if (direction > 0 && stock > 0) {
    const max = isPackPriced(product)
      ? Math.floor(stock / step) * step
      : stock;
    if (max >= min) return Math.min(next, max);
  }
  return next;
}

export function snapOrderQuantity(
  product: Pick<Product, "orderUnit" | "orderQuantity">,
  qty: number,
): number {
  const step = orderQuantityStep(product);
  const min = minOrderQuantity(product);
  if (!Number.isFinite(qty) || qty < min) return min;
  if (step <= 1) return Math.max(min, Math.floor(qty));
  return Math.max(min, Math.round(qty / step) * step);
}

export function hasDiscount(product: Product): boolean {
  return (
    product.discountPrice != null &&
    product.discountPrice > 0 &&
    product.discountPrice < product.price
  );
}

export function isFlashSaleProduct(product: Product): boolean {
  const flash =
    product.isFlashSale ||
    (hasDiscount(product) && product.isFlashSale !== false);
  return flash && hasDiscount(product);
}

export * from "./api";
