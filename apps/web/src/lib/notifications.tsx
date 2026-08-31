"use client";

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from "react";
import { useRouter } from "next/navigation";
import { API_ROUTES, apiFetch } from "./api";
import { useAuth } from "./auth";

export type AppNotification = {
  id: number;
  userId: number;
  role: "user" | "seller" | "admin";
  title: string;
  body: string;
  type: string;
  orderId?: string;
  shopName?: string;
  read: boolean;
  createdAt: string;
};

type ToastItem = AppNotification & { toastId: string; href?: string };

type NotificationsContextValue = {
  items: AppNotification[];
  unreadCount: number;
  toasts: ToastItem[];
  dismissToast: (toastId: string) => void;
  markRead: (id: number) => Promise<void>;
  markAllRead: () => Promise<void>;
  hrefFor: (item: AppNotification) => string;
  notifyLocal: (notice: { title: string; body: string; href?: string }) => void;
};

const NotificationsContext = createContext<NotificationsContextValue | null>(
  null,
);

const POLL_MS = 4000;

function hrefForRole(role: string | undefined): string {
  if (role === "admin") return "/admin/orders/";
  if (role === "seller") return "/seller/orders/";
  return "/orders/";
}

function showBrowserNotification(item: AppNotification) {
  if (typeof window === "undefined" || !("Notification" in window)) return;
  if (Notification.permission !== "granted") return;
  try {
    new Notification(item.title, {
      body: item.body,
      tag: `order-${item.orderId ?? item.id}`,
    });
  } catch {
    // Browser may block if the tab is not focused or Notifications are unavailable.
  }
}

export function NotificationProvider({ children }: { children: ReactNode }) {
  const { profile, ready } = useAuth();
  const [items, setItems] = useState<AppNotification[]>([]);
  const [toasts, setToasts] = useState<ToastItem[]>([]);
  const seenRef = useRef<Set<number>>(new Set());
  const primedRef = useRef(false);
  const userIdRef = useRef<number | undefined>();

  const hrefFor = useCallback(
    (item: AppNotification) => hrefForRole(profile?.role ?? item.role),
    [profile?.role],
  );

  const dismissToast = useCallback((toastId: string) => {
    setToasts((current) => current.filter((toast) => toast.toastId !== toastId));
  }, []);

  const pushToasts = useCallback((fresh: AppNotification[], href?: string) => {
    if (!fresh.length) return;
    const next = fresh.map((item) => ({
      ...item,
      toastId: `${item.id}-${Date.now()}`,
      href,
    }));
    setToasts((current) => [...next, ...current].slice(0, 5));
    for (const item of fresh) showBrowserNotification(item);
    window.setTimeout(() => {
      setToasts((current) =>
        current.filter((toast) => !next.some((item) => item.toastId === toast.toastId)),
      );
    }, 10000);
  }, []);

  const notifyLocal = useCallback(
    (notice: { title: string; body: string; href?: string }) => {
      const item: AppNotification = {
        id: -Date.now(),
        userId: profile?.id ?? 0,
        role: (profile?.role as AppNotification["role"]) ?? "user",
        title: notice.title,
        body: notice.body,
        type: "local",
        read: false,
        createdAt: new Date().toISOString(),
      };
      pushToasts([item], notice.href);
    },
    [profile?.id, profile?.role, pushToasts],
  );

  useEffect(() => {
    if (userIdRef.current !== profile?.id) {
      userIdRef.current = profile?.id;
      seenRef.current = new Set();
      primedRef.current = false;
      setItems([]);
      setToasts([]);
    }
  }, [profile?.id]);

  useEffect(() => {
    if (!ready || profile?.id == null) return;
    let active = true;
    let inFlight = false;

    const load = async () => {
      if (inFlight) return;
      inFlight = true;
      try {
        const data = await apiFetch<{ items: AppNotification[] }>(
          API_ROUTES.notifications,
        );
        if (!active) return;
        const next = data.items ?? [];
        if (!primedRef.current) {
          primedRef.current = true;
          const now = Date.now();
          const fresh = next.filter(
            (item) =>
              !item.read &&
              now - new Date(item.createdAt).getTime() < 8000,
          );
          for (const item of next) seenRef.current.add(item.id);
          setItems(next);
          if (fresh.length) pushToasts(fresh);
          return;
        }
        const fresh = next.filter(
          (item) => !item.read && !seenRef.current.has(item.id),
        );
        for (const item of next) seenRef.current.add(item.id);
        setItems(next);
        if (fresh.length) pushToasts(fresh);
      } catch {
        // Stay quiet when signed out or the API is briefly unreachable.
      } finally {
        inFlight = false;
      }
    };

    void load();
    const timer = window.setInterval(() => {
      void load();
    }, POLL_MS);
    return () => {
      active = false;
      window.clearInterval(timer);
    };
  }, [ready, profile?.id, pushToasts]);

  const markRead = useCallback(async (id: number) => {
    setItems((current) =>
      current.map((item) => (item.id === id ? { ...item, read: true } : item)),
    );
    try {
      await apiFetch(API_ROUTES.notificationRead(id), { method: "POST" });
    } catch {
      // Keep the optimistic read state so the badge does not bounce back.
    }
  }, []);

  const markAllRead = useCallback(async () => {
    setItems((current) => current.map((item) => ({ ...item, read: true })));
    try {
      await apiFetch(API_ROUTES.notificationsReadAll, { method: "POST" });
    } catch {
      // Same as markRead — local state already reflects the user action.
    }
  }, []);

  const unreadCount = useMemo(
    () => items.filter((item) => !item.read).length,
    [items],
  );

  const value = useMemo(
    () => ({
      items,
      unreadCount,
      toasts,
      dismissToast,
      markRead,
      markAllRead,
      hrefFor,
      notifyLocal,
    }),
    [items, unreadCount, toasts, dismissToast, markRead, markAllRead, hrefFor, notifyLocal],
  );

  return (
    <NotificationsContext.Provider value={value}>
      {children}
      <NotificationPermissionPrompt signedIn={Boolean(profile)} />
      <NotificationToasts />
    </NotificationsContext.Provider>
  );
}

function NotificationToasts() {
  const ctx = useContext(NotificationsContext);
  const router = useRouter();
  if (!ctx?.toasts.length) return null;

  return (
    <div className="pointer-events-none fixed inset-x-0 top-3 z-[90] flex justify-center px-3 sm:inset-x-auto sm:right-4 sm:justify-end">
      <div className="flex w-[min(24rem,calc(100%-0.5rem))] flex-col gap-2">
        {ctx.toasts.map((toast) => (
          <div
            key={toast.toastId}
            className="pointer-events-auto rounded-2xl border border-accent/20 bg-white p-4 text-left shadow-2xl"
          >
            <div className="flex items-start justify-between gap-2">
              <button
                type="button"
                className="text-left"
                onClick={() => {
                  if (toast.id > 0) void ctx.markRead(toast.id);
                  ctx.dismissToast(toast.toastId);
                  router.push(toast.href || ctx.hrefFor(toast));
                }}
              >
                <p className="text-sm font-semibold text-accent">{toast.title}</p>
                <p className="mt-1 text-xs leading-relaxed text-neutral-600">
                  {toast.body}
                </p>
              </button>
              <button
                type="button"
                className="text-xs text-neutral-400"
                aria-label="Dismiss notification"
                onClick={() => ctx.dismissToast(toast.toastId)}
              >
                ✕
              </button>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

function NotificationPermissionPrompt({ signedIn }: { signedIn: boolean }) {
  const [visible, setVisible] = useState(false);

  useEffect(() => {
    if (!signedIn || typeof window === "undefined" || !("Notification" in window)) {
      return;
    }
    if (Notification.permission !== "default") return;
    if (sessionStorage.getItem("css-notify-prompt") === "1") return;
    const timer = window.setTimeout(() => setVisible(true), 1200);
    return () => window.clearTimeout(timer);
  }, [signedIn]);

  if (!visible) return null;

  async function enable() {
    try {
      await Notification.requestPermission();
    } catch {
      // Browser may ignore the prompt if it was not triggered by a click.
    }
    sessionStorage.setItem("css-notify-prompt", "1");
    setVisible(false);
  }

  return (
    <div className="fixed inset-0 z-[100] flex items-end justify-center bg-black/40 p-4 sm:items-center">
      <div className="w-full max-w-sm rounded-2xl bg-white p-5 shadow-2xl">
        <p className="font-display text-lg font-bold">Turn on notifications</p>
        <p className="mt-2 text-sm leading-relaxed text-neutral-600">
          Get a popup for new orders, delivery quotes, payments, withdrawals, and
          admin approvals.
        </p>
        <div className="mt-4 flex gap-2">
          <button type="button" className="btn-primary flex-1 py-2.5 text-sm" onClick={() => void enable()}>
            Enable
          </button>
          <button
            type="button"
            className="flex-1 rounded-lg border px-3 py-2.5 text-sm"
            onClick={() => {
              sessionStorage.setItem("css-notify-prompt", "1");
              setVisible(false);
            }}
          >
            Not now
          </button>
        </div>
      </div>
    </div>
  );
}

export function useNotifications(): NotificationsContextValue {
  const ctx = useContext(NotificationsContext);
  if (!ctx) {
    throw new Error("useNotifications must be used within NotificationProvider");
  }
  return ctx;
}
