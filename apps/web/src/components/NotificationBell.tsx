"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useNotifications } from "@/lib/notifications";

function timeAgo(iso: string): string {
  const delta = Date.now() - new Date(iso).getTime();
  const minutes = Math.max(0, Math.round(delta / 60000));
  if (minutes < 1) return "just now";
  if (minutes < 60) return `${minutes}m ago`;
  const hours = Math.round(minutes / 60);
  if (hours < 24) return `${hours}h ago`;
  return `${Math.round(hours / 24)}d ago`;
}

export function NotificationBell({ onDark = false }: { onDark?: boolean }) {
  const { items, unreadCount, markRead, markAllRead, hrefFor } =
    useNotifications();
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    function onDocClick(event: MouseEvent) {
      if (!rootRef.current?.contains(event.target as Node)) setOpen(false);
    }
    document.addEventListener("mousedown", onDocClick);
    return () => document.removeEventListener("mousedown", onDocClick);
  }, []);

  useEffect(() => {
    if (!open || typeof window === "undefined" || !("Notification" in window)) {
      return;
    }
    if (Notification.permission === "default") {
      void Notification.requestPermission();
    }
  }, [open]);

  const buttonClass = onDark
    ? "relative rounded-lg bg-white/15 px-2 py-1 text-white"
    : "relative rounded-lg bg-neutral-100 px-2 py-1 text-neutral-700";

  return (
    <div ref={rootRef} className="relative">
      <button
        type="button"
        className={buttonClass}
        aria-label="Notifications"
        onClick={() => setOpen((value) => !value)}
      >
        <span aria-hidden>🔔</span>
        {unreadCount > 0 && (
          <span className="absolute -right-1 -top-1 flex h-4 min-w-4 items-center justify-center rounded-full bg-[#E06020] px-1 text-[9px] font-bold text-white">
            {unreadCount > 9 ? "9+" : unreadCount}
          </span>
        )}
      </button>
      {open && (
        <div className="absolute right-0 z-50 mt-2 w-[min(20rem,calc(100vw-2rem))] overflow-hidden rounded-xl border bg-white text-neutral-800 shadow-lg">
          <div className="flex items-center justify-between border-b px-3 py-2">
            <p className="text-xs font-semibold">Notifications</p>
            {unreadCount > 0 && (
              <button
                type="button"
                className="text-[11px] text-accent"
                onClick={() => {
                  void markAllRead();
                }}
              >
                Mark all read
              </button>
            )}
          </div>
          <div className="max-h-80 overflow-y-auto">
            {items.length === 0 ? (
              <p className="px-3 py-6 text-center text-xs text-neutral-500">
                No notifications yet.
              </p>
            ) : (
              items.slice(0, 20).map((item) => (
                <Link
                  key={item.id}
                  href={hrefFor(item)}
                  className={`block border-b px-3 py-2 last:border-b-0 ${
                    item.read ? "bg-white" : "bg-accent/5"
                  }`}
                  onClick={() => {
                    void markRead(item.id);
                    setOpen(false);
                  }}
                >
                  <p className="text-xs font-semibold">{item.title}</p>
                  <p className="mt-0.5 text-[11px] text-neutral-600">{item.body}</p>
                  <p className="mt-1 text-[10px] text-neutral-400">
                    {timeAgo(item.createdAt)}
                  </p>
                </Link>
              ))
            )}
          </div>
        </div>
      )}
    </div>
  );
}
