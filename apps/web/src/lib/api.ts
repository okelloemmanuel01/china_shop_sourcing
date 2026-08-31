"use client";

import { API_ROUTES } from "@pikup/shared";
import { getFirebaseAuth } from "./firebase";

const DEFAULT_PRODUCTION_API = "https://chinashopsourcing.shop/shoppia-api";

const API_URL =
  process.env.NEXT_PUBLIC_API_URL?.replace(/\/$/, "") ||
  (process.env.NODE_ENV === "production" ? DEFAULT_PRODUCTION_API : "http://localhost:3005");

export function apiBaseUrl(): string {
  return API_URL;
}

export async function getIdToken(forceRefresh = false): Promise<string | null> {
  try {
    const user = getFirebaseAuth().currentUser;
    if (!user) return null;
    const tokenPromise = user.getIdToken(forceRefresh);
    const timeout = new Promise<null>((resolve) =>
      window.setTimeout(() => resolve(null), 12000),
    );
    return (await Promise.race([tokenPromise, timeout])) ?? null;
  } catch {
    return null;
  }
}

export async function apiFetch<T = unknown>(
  path: string,
  init?: RequestInit,
): Promise<T> {
  if (!API_URL) {
    throw new Error("China Shop Sourcing API is not configured.");
  }
  const token = await getIdToken();
  if (!token) {
    throw new Error("Sign in to continue.");
  }
  const controller = new AbortController();
  const timeout = window.setTimeout(() => controller.abort(), 12000);
  try {
    const res = await fetch(`${API_URL}${path}`, {
      ...init,
      signal: init?.signal ?? controller.signal,
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        Authorization: `Bearer ${token}`,
        ...(init?.headers ?? {}),
      },
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) {
      const message =
        (body as { error?: string }).error ||
        `Request failed (${res.status})`;
      throw new Error(message);
    }
    return body as T;
  } catch (err) {
    if (err instanceof Error && err.name === "AbortError") {
      throw new Error("Could not reach the China Shop Sourcing API.");
    }
    throw err;
  } finally {
    window.clearTimeout(timeout);
  }
}

export { API_ROUTES };
