"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useAuth, accountHomePath } from "@/lib/auth";
import { isFirebaseConfigured } from "@/lib/firebase";

export default function LoginPage() {
  const { login, loginWithGoogle, ready, profile, profileReady, firebaseUser } = useAuth();
  const router = useRouter();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (ready && profileReady && firebaseUser && profile && !loading) {
      router.replace(accountHomePath(profile));
    }
  }, [ready, profileReady, firebaseUser, profile, loading, router]);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError("");
    setLoading(true);
    try {
      const signedIn = await login(email.trim(), password);
      router.replace(accountHomePath(signedIn));
    } catch (err) {
      setError(err instanceof Error ? err.message : "Login failed");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="flex min-h-screen items-stretch justify-center bg-accent sm:items-center sm:p-6">
      <div className="flex w-full max-w-md flex-col overflow-hidden bg-accent sm:rounded-2xl sm:shadow-2xl">
        <div className="relative overflow-hidden px-6 pb-8 pt-12 text-center text-white sm:pt-10">
          <div className="pointer-events-none absolute -right-10 -top-10 h-32 w-32 rounded-full bg-white/10" />
          <div className="pointer-events-none absolute left-8 top-16 h-16 w-16 rounded-full bg-white/5" />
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
          <p className="mt-2 text-sm text-white/70">Global Procurement Solutions</p>
        </div>

        <div className="flex flex-1 flex-col rounded-t-3xl bg-white px-6 pb-10 pt-8 sm:rounded-b-2xl sm:pb-8">
          <h1 className="font-display text-xl font-bold text-black">Welcome back</h1>
          <p className="mt-1 text-sm text-neutral-500">Sign in to continue</p>

          {!isFirebaseConfigured() && (
            <p className="mt-3 rounded-lg bg-amber-50 p-2 text-xs text-amber-800">
              Firebase is not configured on this site. Sign-in will not work until it is rebuilt with valid keys.
            </p>
          )}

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
                {showPassword ? (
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
                ) : (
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
                )}
              </button>
            </div>
            <div className="flex justify-end">
              <Link
                href={
                  email.trim()
                    ? `/forgot-password/?email=${encodeURIComponent(email.trim())}`
                    : "/forgot-password/"
                }
                className="text-xs font-medium text-accent hover:underline"
              >
                Forgot password?
              </Link>
            </div>
            {error && <p className="text-xs text-red-600">{error}</p>}
            <button type="submit" className="btn-primary w-full py-3" disabled={loading}>
              {loading ? "Signing in…" : "Sign in"}
            </button>
          </form>

          <div className="my-5 flex items-center gap-3 text-xs text-neutral-400">
            <span className="h-px flex-1 bg-neutral-200" />
            or
            <span className="h-px flex-1 bg-neutral-200" />
          </div>

          <button
            type="button"
            className="w-full rounded-lg border border-neutral-200 bg-white py-3 text-sm font-medium text-black transition hover:bg-neutral-50"
            disabled={loading}
            onClick={async () => {
              setError("");
              setLoading(true);
              try {
                const signedIn = await loginWithGoogle();
                router.replace(accountHomePath(signedIn));
              } catch (e) {
                setError(e instanceof Error ? e.message : String(e));
              } finally {
                setLoading(false);
              }
            }}
          >
            Continue with Google
          </button>

          <p className="mt-6 text-center text-xs text-neutral-500">
            No account?{" "}
            <Link href="/register/" className="font-semibold text-accent underline">
              Register
            </Link>
          </p>
          <p className="mt-3 text-center">
            <Link href="/home/" className="text-xs font-medium text-neutral-500 hover:text-accent hover:underline">
              Continue shopping without an account
            </Link>
          </p>
        </div>
      </div>
    </div>
  );
}
