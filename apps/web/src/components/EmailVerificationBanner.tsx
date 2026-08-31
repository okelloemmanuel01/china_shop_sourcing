"use client";

import { useEffect, useState } from "react";
import { useAuth } from "@/lib/auth";

const RESEND_COOLDOWN_MS = 30_000;

/**
 * Persistent, dismissible-by-verifying reminder shown anywhere in the app
 * for an account that registered with email/password but hasn't clicked the
 * verification link yet. Google sign-in accounts are already verified by
 * Google, so this never shows for them.
 */
export function EmailVerificationBanner() {
  const { firebaseUser, resendVerificationEmail, refreshEmailVerified } =
    useAuth();
  const [verified, setVerified] = useState<boolean | null>(null);
  const [sending, setSending] = useState(false);
  const [sentAt, setSentAt] = useState(0);
  const [error, setError] = useState("");
  const [now, setNow] = useState(0);

  useEffect(() => {
    setVerified(firebaseUser?.emailVerified ?? null);
  }, [firebaseUser]);

  useEffect(() => {
    if (!firebaseUser || verified) return;
    const onFocus = () => {
      void refreshEmailVerified().then(setVerified);
    };
    window.addEventListener("focus", onFocus);
    document.addEventListener("visibilitychange", onFocus);
    return () => {
      window.removeEventListener("focus", onFocus);
      document.removeEventListener("visibilitychange", onFocus);
    };
  }, [firebaseUser, verified, refreshEmailVerified]);

  useEffect(() => {
    if (!sentAt) return;
    const timer = window.setInterval(() => setNow(Date.now()), 1000);
    return () => window.clearInterval(timer);
  }, [sentAt]);

  if (!firebaseUser || verified !== false) return null;

  const cooldownLeft = sentAt
    ? Math.max(0, Math.ceil((sentAt + RESEND_COOLDOWN_MS - now) / 1000))
    : 0;

  async function handleResend() {
    setError("");
    setSending(true);
    try {
      await resendVerificationEmail();
      setSentAt(Date.now());
      setNow(Date.now());
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not send email");
    } finally {
      setSending(false);
    }
  }

  return (
    <div className="flex flex-wrap items-center justify-center gap-x-3 gap-y-1 bg-amber-50 px-4 py-2 text-center text-xs text-amber-800">
      <span>
        Verify your email ({firebaseUser.email}) to secure your account.
      </span>
      {error && <span className="text-red-600">{error}</span>}
      <button
        type="button"
        onClick={() => void handleResend()}
        disabled={sending || cooldownLeft > 0}
        className="font-semibold underline underline-offset-2 disabled:opacity-60"
      >
        {sending
          ? "Sending…"
          : cooldownLeft > 0
            ? `Resend in ${cooldownLeft}s`
            : sentAt
              ? "Resend email"
              : "Send verification email"}
      </button>
    </div>
  );
}
