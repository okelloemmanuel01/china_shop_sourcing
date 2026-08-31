"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.API_ROUTES = void 0;
exports.API_ROUTES = {
    health: "/health",
    usersMe: "/users/me",
    users: "/users",
    products: "/products",
    product: (id) => `/products/${id}`,
    shops: "/shops",
    shop: (id) => `/shops/${id}`,
    orders: "/orders",
    order: (id) => `/orders/${id}`,
    orderStatus: (id) => `/orders/${id}/status`,
    quoteDelivery: (id) => `/orders/${id}/quote-delivery`,
    dispatchOrder: (id) => `/orders/${id}/dispatch`,
    confirmDelivered: (id) => `/orders/${id}/confirm-delivered`,
    walletsMe: "/wallets/me",
    walletTransactions: "/wallets/me/transactions",
    settings: "/settings",
    withdrawals: "/withdrawals",
    withdrawalsMe: "/withdrawals/me",
    notifications: "/notifications",
    notificationRead: (id) => `/notifications/${id}/read`,
    notificationsReadAll: "/notifications/read-all",
    iotecCollect: "/payments/iotec/collect",
    iotecStatus: (trackingId) => `/payments/iotec/${trackingId}`,
};
