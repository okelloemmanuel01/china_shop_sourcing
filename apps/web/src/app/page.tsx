"use client";

import { useEffect, useRef } from "react";
import { useRouter } from "next/navigation";
import { useAuth, accountHomePath } from "@/lib/auth";

const GUEST_WAIT_MS = 1200;
const SIGNED_IN_WAIT_MS = 3500;

function markBooted() {
  document.documentElement.setAttribute("data-shop-booted", "1");
}

export default function RootPage() {
  const { ready, profile, profileReady, firebaseUser } = useAuth();
  const router = useRouter();
  const profileRef = useRef(profile);
  const userRef = useRef(firebaseUser);
  const profileReadyRef = useRef(profileReady);
  profileRef.current = profile;
  userRef.current = firebaseUser;
  profileReadyRef.current = profileReady;

  useEffect(() => {
    markBooted();
    router.prefetch("/home/");
  }, [router]);

  useEffect(() => {
    if (!ready) return;
    markBooted();
    if (!firebaseUser) {
      router.replace("/home/");
      return;
    }
    if (profileReady) {
      router.replace(accountHomePath(profile));
    }
  }, [ready, firebaseUser, profile, profileReady, router]);

  useEffect(() => {
    const guestTimer = window.setTimeout(() => {
      if (!userRef.current) {
        markBooted();
        router.replace("/home/");
      }
    }, GUEST_WAIT_MS);
    const signedTimer = window.setTimeout(() => {
      if (!userRef.current) return;
      if (!profileReadyRef.current || !profileRef.current) return;
      markBooted();
      router.replace(accountHomePath(profileRef.current));
    }, SIGNED_IN_WAIT_MS);
    return () => {
      window.clearTimeout(guestTimer);
      window.clearTimeout(signedTimer);
    };
  }, [router]);

  return (
    <div
      className="flex min-h-screen flex-col items-center justify-center px-6 text-white"
      style={{
        minHeight: "100vh",
        background: "#E53935",
        color: "#fff",
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
        textAlign: "center",
      }}
    >
      <link rel="prefetch" href="/home/" />
      <img
        src="/logo-192.png"
        alt=""
        width={96}
        height={96}
        fetchPriority="high"
        decoding="async"
        className="mb-4 h-24 w-24 rounded-full bg-white object-contain"
        style={{
          width: 96,
          height: 96,
          marginBottom: 16,
          borderRadius: "999px",
          background: "#fff",
          objectFit: "contain",
        }}
      />
      <p className="font-display text-3xl font-bold tracking-tight">China Shop</p>
      <p className="mt-1 text-sm font-bold uppercase tracking-[0.28em] text-black">
        Sourcing
      </p>
      <p className="mt-3 text-sm text-white/70">Loading your shop…</p>
      <div className="shoppia-boot-bar mt-5" aria-hidden>
        <span />
      </div>
      <a href="/home/" className="shoppia-boot-skip">
        Continue to shop
      </a>
    </div>
  );
}
