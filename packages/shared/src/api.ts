export const API_ROUTES = {
  health: "/health",
  usersMe: "/users/me",
  users: "/users",
  catalogProducts: "/catalog/products",
  catalogProduct: (id: string) => `/catalog/products/${id}`,
  products: "/products",
  product: (id: string) => `/products/${id}`,
  shops: "/shops",
  shop: (id: string) => `/shops/${id}`,
  orders: "/orders",
  order: (id: string) => `/orders/${id}`,
  orderStatus: (id: string) => `/orders/${id}/status`,
  quoteDelivery: (id: string) => `/orders/${id}/quote-delivery`,
  dispatchOrder: (id: string) => `/orders/${id}/dispatch`,
  confirmDelivered: (id: string) => `/orders/${id}/confirm-delivered`,
  walletsMe: "/wallets/me",
  walletTransactions: "/wallets/me/transactions",
  settings: "/settings",
  withdrawals: "/withdrawals",
  withdrawalsMe: "/withdrawals/me",
  withdrawalsOtp: "/withdrawals/otp",
  withdrawalApprove: (id: string) => `/withdrawals/${id}/approve`,
  withdrawalReject: (id: string) => `/withdrawals/${id}/reject`,
  notifications: "/notifications",
  notificationRead: (id: string | number) => `/notifications/${id}/read`,
  notificationsReadAll: "/notifications/read-all",
  iotecCollect: "/payments/iotec/collect",
  iotecStatus: (trackingId: string) => `/payments/iotec/${trackingId}`,
} as const;

export const ORDER_STATUSES = [
  "awaiting_payment",
  "received",
  "delivery_quoted",
  "delivery_paid",
  "on_for_delivery",
  "delivered",
  "cancelled",
] as const;

export type OrderStatus = (typeof ORDER_STATUSES)[number];

export function deliveryTrackingIdFor(orderId: string | number): string {
  return `${orderId}-delivery`;
}

export type ApiUserProfile = {
  id: number;
  uid: string;
  name: string;
  email: string;
  phone?: string | null;
  role: "user" | "seller" | "admin";
};

export type CreateOrderPayload = {
  items: Array<{
    product_id: string;
    product_name: string;
    product_image?: string;
    shop_id: number;
    shop_name?: string;
    quantity: number;
    price: number;
  }>;
  shop_id?: number;
  shop_name?: string;
  seller_ids?: number[];
  total_amount: number;
  product_total?: number;
  delivery_address: string;
  delivery_area?: string;
  delivery_notes?: string;
  delivery_latitude?: number;
  delivery_longitude?: number;
  phone?: string;
  customer_name?: string;
  payment_method?: string;
  payment_status?: string;
  payment_transaction_id?: string;
  order_tracking_id?: string;
  order_status?: string;
  source?: string;
};

export type IotecCollectPayload = {
  order_tracking_id: string;
  amount: number;
  customer_phone: string;
  customer_name?: string;
  payment_kind?: "product" | "delivery";
};

export type IotecPaymentStatus = {
  trackingId: string;
  paymentKind?: string;
  status: string;
  transactionId?: string;
  iotecStatus?: string;
  payer?: string;
  error?: string;
  amount?: number;
  mock?: boolean;
};

export type WalletSummary = {
  userId: number;
  balance: number;
  totalEarned: number;
  totalWithdrawn: number;
};
