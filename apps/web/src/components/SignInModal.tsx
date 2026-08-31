"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import type { PikUpUser } from "@pikup/shared";
import { useAuth, destinationAfterSignIn } from "@/lib/auth";
import { isFirebaseConfigured } from "@/lib/firebase";

export function SignInModal({
  open,
  nextPath,
  onClose,
}: {
  open: boolean;
  nextPath: string | null;
  onClose: () => void;
}) {
  const { login, loginWithGoogle, firebaseUser } = useAuth();
  const router = useRouter();
  const [emailMode, setEmailMode] = useState(false);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!open) {
      setEmailMode(false);
      setEmail("");
      setPassword("");
      setShowPassword(false);
      setError("");
      setLoading(false);
    }
  }, [open]);

  useEffect(() => {
    if (open && firebaseUser) onClose();
  }, [open, firebaseUser, onClose]);

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open, onClose]);

  if (!open) return null;

  async function afterAuth(signedIn: PikUpUser) {
    const destination = destinationAfterSignIn(signedIn, nextPath);
    onClose();
    router.push(destination);
  }

  async function onEmailSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError("");
    setLoading(true);
    try {
      const signedIn = await login(email.trim(), password);
      await afterAuth(signedIn);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Sign in failed");
    } finally {
      setLoading(false);
    }
  }

  async function onGoogle() {
    setError("");
    setLoading(true);
    try {
      const signedIn = await loginWithGoogle();
      await afterAuth(signedIn);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Google sign in failed");
    } finally {
      setLoading(false);
    }
  }

  if (firebaseUser) {
    return null;
  }

  return (
    <div className="fixed inset-0 z-[80] flex items-end justify-center sm:items-center sm:p-4">
      <button
        type="button"
        className="absolute inset-0 bg-black/50"
        aria-label="Close sign in"
        onClick={onClose}
      />
      <div
        role="dialog"
        aria-modal="true"
        aria-labelledby="sign-in-title"
        className="relative w-full max-w-md rounded-t-3xl bg-white px-5 pb-8 pt-5 shadow-2xl sm:rounded-2xl sm:px-6 sm:pb-6"
      >
        <div className="mx-auto mb-4 h-1 w-10 rounded-full bg-neutral-200 sm:hidden" />
        <div className="flex items-start justify-between gap-3">
          <h2 id="sign-in-title" className="font-display text-xl font-bold text-black">
            Sign in
          </h2>
          <button
            type="button"
            onClick={onClose}
            className="rounded-full p-1 text-neutral-400 hover:bg-neutral-100 hover:text-neutral-700"
            aria-label="Close"
          >
            <svg
              xmlns="http://www.w3.org/2000/svg"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              strokeWidth="2"
              className="h-5 w-5"
            >
              <path d="M18 6 6 18M6 6l12 12" />
            </svg>
          </button>
        </div>
        <p className="mt-1 text-sm text-neutral-500">
          Browse freely. Sign in to checkout, track orders, and use your wallet.
        </p>

        {!isFirebaseConfigured() && (
          <p className="mt-3 rounded-lg bg-amber-50 p-2 text-xs text-amber-800">
            Sign-in is not configured on this site yet.
          </p>
        )}

        {error && <p className="mt-3 text-xs text-red-600">{error}</p>}

        {!emailMode ? (
          <div className="mt-5 space-y-3">
            <button
              type="button"
              disabled={loading}
              onClick={() => void onGoogle()}
              className="flex w-full items-center justify-center gap-3 rounded-xl border border-neutral-200 bg-white py-3.5 text-sm font-semibold text-black shadow-sm transition hover:bg-neutral-50 disabled:opacity-60"
            >
              <GoogleMark />
              Google
            </button>
            <button
              type="button"
              disabled={loading}
              onClick={() => {
                setError("");
                setEmailMode(true);
              }}
              className="w-full rounded-xl bg-brand-orange py-3.5 text-sm font-semibold text-white transition hover:bg-[#c85418] disabled:opacity-60"
            >
              E-mail or phone
            </button>
          </div>
        ) : (
          <form onSubmit={onEmailSubmit} className="mt-5 space-y-3">
            <button
              type="button"
              className="text-xs font-medium text-accent hover:underline"
              onClick={() => {
                setEmailMode(false);
                setError("");
              }}
            >
              ← All sign-in options
            </button>
            <input
              className="input"
              type="email"
              placeholder="Email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
              autoComplete="email"
              autoFocus
            />
            <div className="relative">
              <input
                className="input pr-11"
                type={showPassword ? "text" : "password"}
                placeholder="Password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                required
                autoComplete="current-password"
              />
              <button
                type="button"
                className="absolute inset-y-0 right-0 flex items-center px-3 text-neutral-500 hover:text-neutral-800"
                onClick={() => setShowPassword((v) => !v)}
                aria-label={showPassword ? "Hide password" : "Show password"}
              >
                {showPassword ? <EyeOffIcon /> : <EyeIcon />}
              </button>
            </div>
            <div className="flex justify-end">
              <Link
                href={
                  email.trim()
                    ? `/forgot-password/?email=${encodeURIComponent(email.trim())}`
                    : "/forgot-password/"
                }
                onClick={onClose}
                className="text-xs font-medium text-accent hover:underline"
              >
                Forgot password?
              </Link>
            </div>
            <button
              type="submit"
              className="btn-primary w-full py-3"
              disabled={loading}
            >
              {loading ? "Signing in…" : "Sign in"}
            </button>
          </form>
        )}

        <p className="mt-5 text-center text-sm text-neutral-600">
          Don&apos;t have an account?{" "}
          <Link
            href="/register/"
            onClick={onClose}
            className="font-semibold text-brand-orange hover:underline"
          >
            Sign up
          </Link>
        </p>
        <p className="mt-4 text-center text-[11px] leading-relaxed text-neutral-400">
          By continuing you agree to the Policy and Rules.
        </p>
      </div>
    </div>
  );
}

function GoogleMark() {
  return (
    <svg viewBox="0 0 24 24" className="h-5 w-5" aria-hidden>
      <path
        fill="#4285F4"
        d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92c-.26 1.37-1.04 2.53-2.21 3.31v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.09z"
      />
      <path
        fill="#34A853"
        d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z"
      />
      <path
        fill="#FBBC05"
        d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l2.85-2.22.81-.62z"
      />
      <path
        fill="#EA4335"
        d="M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z"
      />
    </svg>
  );
}

function EyeIcon() {
  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      className="h-5 w-5"
      aria-hidden
    >
      <path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z" />
      <circle cx="12" cy="12" r="3" />
    </svg>
  );
}

function EyeOffIcon() {
  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      className="h-5 w-5"
      aria-hidden
    >
      <path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94" />
      <path d="M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19" />
      <path d="M14.12 14.12a3 3 0 1 1-4.24-4.24" />
      <line x1="1" y1="1" x2="23" y2="23" />
    </svg>
  );
}
