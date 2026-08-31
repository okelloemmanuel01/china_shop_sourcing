"use client";

import { FormEvent, Suspense, useMemo, useState } from "react";
import Link from "next/link";
import { useSearchParams } from "next/navigation";
import {
  getFirebaseAuth,
  isFirebaseConfigured,
  sendPasswordResetEmail,
} from "@/lib/firebase";

function ForgotPasswordForm() {
  const searchParams = useSearchParams();
  const initialEmail = useMemo(
    () => searchParams.get("email")?.trim() ?? "",
    [searchParams],
  );
  const [email, setEmail] = useState(initialEmail);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [sent, setSent] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setError("");
    setSent(false);
    const value = email.trim();
    if (!value) {
      setError("Enter the email for your account.");
      return;
    }
    if (!isFirebaseConfigured()) {
      setError("Firebase is not configured on this site.");
      return;
    }
    setLoading(true);
    try {
      await sendPasswordResetEmail(getFirebaseAuth(), value);
      setSent(true);
    } catch (err) {
      setError(
        err instanceof Error ? err.message : "Could not send reset email.",
      );
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="flex min-h-screen items-stretch justify-center bg-accent sm:items-center sm:p-6">
      <div className="flex w-full max-w-md flex-col overflow-hidden bg-accent sm:rounded-2xl sm:shadow-2xl">
        <div className="relative overflow-hidden px-6 pb-8 pt-12 text-center text-white sm:pt-10">
          <div className="mb-4 flex justify-center">
            <img
              src="/logo-192.png"
              alt="China Shop Sourcing"
              className="h-24 w-24 rounded-full bg-white object-contain"
            />
          </div>
          <p className="font-display text-3xl font-bold tracking-tight">China Shop</p>
          <p className="mt-1 text-sm font-bold uppercase tracking-[0.28em] text-black">
            Sourcing
          </p>
          <p className="mt-2 text-sm text-white/70">Reset your password</p>
        </div>

        <div className="flex flex-1 flex-col rounded-t-3xl bg-white px-6 pb-10 pt-8 sm:rounded-b-2xl sm:pb-8">
          <h1 className="font-display text-xl font-bold text-black">Forgot password</h1>
          <p className="mt-1 text-sm text-neutral-500">
            We&apos;ll email you a link to choose a new password.
          </p>

          {sent ? (
            <div className="mt-6 space-y-4">
              <p className="rounded-lg bg-accent-soft px-3 py-3 text-sm text-accent">
                Check <span className="font-semibold">{email.trim()}</span> for a
                reset link. It may take a minute to arrive.
              </p>
              <Link href="/login/" className="btn-primary inline-flex w-full justify-center py-3">
                Back to sign in
              </Link>
            </div>
          ) : (
            <form onSubmit={onSubmit} className="mt-6 space-y-3">
              <input
                className="input"
                type="email"
                placeholder="Email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                required
                autoComplete="email"
              />
              {error && <p className="text-xs text-red-600">{error}</p>}
              <button type="submit" className="btn-primary w-full py-3" disabled={loading}>
                {loading ? "Sending…" : "Send reset link"}
              </button>
            </form>
          )}

          <p className="mt-6 text-center text-xs text-neutral-500">
            Remembered it?{" "}
            <Link href="/login/" className="font-semibold text-accent underline">
              Sign in
            </Link>
          </p>
        </div>
      </div>
    </div>
  );
}

export default function ForgotPasswordPage() {
  return (
    <Suspense
      fallback={
        <div className="flex min-h-screen items-center justify-center bg-accent text-white">
          Loading…
        </div>
      }
    >
      <ForgotPasswordForm />
    </Suspense>
  );
}
