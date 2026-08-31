"use client";

import { useEffect, useRef, useState } from "react";
import { usePathname, useRouter } from "next/navigation";
import { accountHomePath, isSellerAwaitingApproval, useAuth } from "@/lib/auth";
import type { UserRole } from "@pikup/shared";
import { PikUpLoading } from "@/components/PikUpLoading";
import { useSignInPrompt } from "@/lib/signInPrompt";

export function AuthGuard({
  children,
  roles,
  loginPath = "/login/",
  mode = "redirect",
}: {
  children: React.ReactNode;
  roles?: UserRole[];
  loginPath?: string;
  mode?: "redirect" | "prompt";
}) {
  const { ready, firebaseUser, profile, profileReady } = useAuth();
  const { openSignIn } = useSignInPrompt();
  const router = useRouter();
  const pathname = usePathname();
  const prompted = useRef(false);
  const [profileWaitExpired, setProfileWaitExpired] = useState(false);
  // The auth layer briefly flips profileReady back to false whenever it
  // silently re-syncs the profile in the background (e.g. after a token
  // refresh) — not just on the very first load. Without this, every one of
  // those background refreshes replaced the whole page with the full-screen
  // spinner again, which is what made navigation feel jumpy/reloading.
  // Once we've shown real content for this profile once, later refreshes
  // should happen quietly instead of blocking the page again.
  const hasResolvedProfile = useRef(false);
  useEffect(() => {
    if (profile) hasResolvedProfile.current = true;
  }, [profile]);

  useEffect(() => {
    if (!ready) return;
    if (firebaseUser) {
      prompted.current = false;
      if (!profileReady) return;
      if (profile) {
        const onPending =
          pathname === "/pending" || pathname.startsWith("/pending/");
        const sellerArea = pathname.startsWith("/seller");
        if (isSellerAwaitingApproval(profile) && sellerArea) {
          router.replace("/pending/");
          return;
        }
        if (!isSellerAwaitingApproval(profile) && onPending) {
          router.replace(accountHomePath(profile));
          return;
        }
        if (roles && !roles.includes(profile.role)) {
          router.replace(accountHomePath(profile));
        }
      }
      return;
    }
    if (mode === "prompt") {
      if (!prompted.current) {
        prompted.current = true;
        const next =
          typeof window !== "undefined"
            ? `${window.location.pathname}${window.location.search}`
            : pathname.endsWith("/")
              ? pathname
              : `${pathname}/`;
        openSignIn(next);
      }
      return;
    }
    router.replace(loginPath);
  }, [
    ready,
    firebaseUser,
    profile,
    profileReady,
    roles,
    router,
    loginPath,
    mode,
    openSignIn,
    pathname,
  ]);

  useEffect(() => {
    if (!firebaseUser || profileReady) {
      setProfileWaitExpired(false);
      return;
    }
    const wait = window.setTimeout(() => setProfileWaitExpired(true), 3500);
    return () => window.clearTimeout(wait);
  }, [firebaseUser, profileReady]);

  useEffect(() => {
    // Only bail out to the customer home when we have never successfully
    // resolved a profile at all (e.g. the very first login is stuck). Once a
    // seller's role has been resolved once, a slow background re-sync later
    // in the session must not bounce them out of the seller area — that was
    // exactly what caused sellers to randomly land back on /home/ while
    // browsing, whenever any later profile refresh took a moment longer
    // than this timeout.
    if (
      !profileWaitExpired ||
      profileReady ||
      !firebaseUser ||
      !roles ||
      hasResolvedProfile.current
    ) {
      return;
    }
    router.replace("/home/");
  }, [profileWaitExpired, profileReady, firebaseUser, roles, router]);

  if (!ready) {
    return (
      <PikUpLoading
        fullScreen={mode === "redirect"}
        label={mode === "prompt" ? "Loading…" : "Opening your shop…"}
      />
    );
  }

  if (!firebaseUser) {
    if (mode === "prompt") {
      return (
        <div className="mx-auto max-w-sm py-16 text-center">
          <h1 className="font-display text-xl font-bold">Sign in to continue</h1>
          <p className="mt-2 text-sm text-neutral-600">
            This action needs an account. You can keep browsing the shop without
            signing in.
          </p>
          <button
            type="button"
            className="btn-primary mt-5 px-6 py-2.5"
            onClick={() => {
              const next =
                typeof window !== "undefined"
                  ? `${window.location.pathname}${window.location.search}`
                  : pathname.endsWith("/")
                    ? pathname
                    : `${pathname}/`;
              openSignIn(next);
            }}
          >
            Sign in
          </button>
        </div>
      );
    }
    return <PikUpLoading fullScreen label="Signing you in…" />;
  }

  if (
    firebaseUser &&
    (!profile || !profileReady) &&
    !profileWaitExpired &&
    !hasResolvedProfile.current
  ) {
    if (roles || mode === "redirect") {
      return (
        <PikUpLoading
          fullScreen={mode === "redirect"}
          label="Loading your account…"
        />
      );
    }
    return <>{children}</>;
  }

  if (
    firebaseUser &&
    profileWaitExpired &&
    (!profile || !profileReady) &&
    roles &&
    !hasResolvedProfile.current
  ) {
    return (
      <PikUpLoading
        fullScreen={mode === "redirect"}
        label="Opening your shop…"
      />
    );
  }

  if (profile && roles && !roles.includes(profile.role)) {
    return <PikUpLoading label="Redirecting…" />;
  }

  if (isSellerAwaitingApproval(profile) && pathname.startsWith("/seller")) {
    return <PikUpLoading label="Redirecting…" />;
  }

  return <>{children}</>;
}
