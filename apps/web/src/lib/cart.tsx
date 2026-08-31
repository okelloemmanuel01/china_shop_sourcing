"use client";

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from "react";
import type { Product } from "@pikup/shared";
import {
  orderLineTotal,
  snapOrderQuantity,
} from "@pikup/shared";

export type CartItem = {
  product: Product;
  quantity: number;
};

type CartContextValue = {
  items: CartItem[];
  shopId: number | null;
  shopName: string | null;
  addItem: (product: Product, qty?: number) => boolean;
  replaceWith: (product: Product, qty?: number) => void;
  removeItem: (productId: string) => void;
  updateQty: (productId: string, qty: number) => void;
  clear: () => void;
  total: number;
  count: number;
};

const CART_KEY = "pikup_web_cart";

const CartContext = createContext<CartContextValue | null>(null);

export function CartProvider({ children }: { children: ReactNode }) {
  const [items, setItems] = useState<CartItem[]>([]);

  useEffect(() => {
    try {
      const raw = localStorage.getItem(CART_KEY);
      if (raw) setItems(JSON.parse(raw));
    } catch {
      localStorage.removeItem(CART_KEY);
    }
  }, []);

  const persist = useCallback((next: CartItem[]) => {
    setItems(next);
    localStorage.setItem(CART_KEY, JSON.stringify(next));
  }, []);

  const shopId = items[0]?.product.shopId ?? null;
  const shopName = items[0]?.product.shopName ?? null;

  const addItem = useCallback(
    (product: Product, qty = 1) => {
      if (items.length > 0 && items[0].product.shopId !== product.shopId) {
        return false;
      }
      const idx = items.findIndex((i) => i.product.id === product.id);
      const next = [...items];
      if (idx >= 0) {
        next[idx] = {
          ...next[idx],
          quantity: snapOrderQuantity(
            product,
            next[idx].quantity + snapOrderQuantity(product, qty),
          ),
        };
      } else {
        next.push({
          product,
          quantity: snapOrderQuantity(product, qty),
        });
      }
      persist(next);
      return true;
    },
    [items, persist],
  );

  const replaceWith = useCallback(
    (product: Product, qty = 1) => {
      persist([
        { product, quantity: snapOrderQuantity(product, qty) },
      ]);
    },
    [persist],
  );

  const removeItem = useCallback(
    (productId: string) => {
      persist(items.filter((i) => i.product.id !== productId));
    },
    [items, persist],
  );

  const updateQty = useCallback(
    (productId: string, qty: number) => {
      persist(
        items.map((i) => {
          if (i.product.id !== productId) return i;
          return {
            ...i,
            quantity: snapOrderQuantity(i.product, qty),
          };
        }),
      );
    },
    [items, persist],
  );

  const clear = useCallback(() => {
    persist([]);
  }, [persist]);

  const total = items.reduce(
    (sum, i) => sum + orderLineTotal(i.product, i.quantity),
    0,
  );
  const count = items.reduce((sum, i) => sum + i.quantity, 0);

  const value = useMemo(
    () => ({
      items,
      shopId,
      shopName,
      addItem,
      replaceWith,
      removeItem,
      updateQty,
      clear,
      total,
      count,
    }),
    [
      items,
      shopId,
      shopName,
      addItem,
      replaceWith,
      removeItem,
      updateQty,
      clear,
      total,
      count,
    ],
  );

  return (
    <CartContext.Provider value={value}>{children}</CartContext.Provider>
  );
}

export function useCart() {
  const ctx = useContext(CartContext);
  if (!ctx) throw new Error("useCart must be used within CartProvider");
  return ctx;
}
