"use strict";
var __createBinding = (this && this.__createBinding) || (Object.create ? (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    var desc = Object.getOwnPropertyDescriptor(m, k);
    if (!desc || ("get" in desc ? !m.__esModule : desc.writable || desc.configurable)) {
      desc = { enumerable: true, get: function() { return m[k]; } };
    }
    Object.defineProperty(o, k2, desc);
}) : (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    o[k2] = m[k];
}));
var __exportStar = (this && this.__exportStar) || function(m, exports) {
    for (var p in m) if (p !== "default" && !Object.prototype.hasOwnProperty.call(exports, p)) __createBinding(exports, m, p);
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.brand = void 0;
exports.finalPrice = finalPrice;
exports.hasDiscount = hasDiscount;
exports.isFlashSaleProduct = isFlashSaleProduct;
exports.brand = {
    accent: "#000000",
    accentSoft: "#F5F5F5",
    red: "#E53935",
    flashYellow: "#FFD600",
    saleBlue: "#1565C0",
    white: "#FFFFFF",
    charcoal: "#1A1A1A",
    muted: "#757575",
    background: "#FAFAFA",
    border: "#E0E0E0",
};
function finalPrice(product) {
    if (product.discountPrice != null &&
        product.discountPrice > 0 &&
        product.discountPrice < product.price) {
        return product.discountPrice;
    }
    return product.price;
}
function hasDiscount(product) {
    return (product.discountPrice != null &&
        product.discountPrice > 0 &&
        product.discountPrice < product.price);
}
function isFlashSaleProduct(product) {
    const flash = product.isFlashSale ||
        (hasDiscount(product) && product.isFlashSale !== false);
    return flash && hasDiscount(product);
}
__exportStar(require("./api"), exports);
