"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { accountHomePath, useAuth } from "@/lib/auth";
import type { UserRole } from "@pikup/shared";

const SELLER_TERMS =
  "China Shop Sourcing charges a 10% commission on every sale made through the platform. Your shop stays pending until an admin verifies your national ID and business registration certificate.";

export default function RegisterPage() {
  const { register, ready, firebaseUser, profile, profileReady } = useAuth();
  const router = useRouter();
  const [name, setName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [role, setRole] = useState<UserRole>("user");
  const [shopName, setShopName] = useState("");
  const [shopLocation, setShopLocation] = useState("");
  const [shopLatitude, setShopLatitude] = useState<number | undefined>();
  const [shopLongitude, setShopLongitude] = useState<number | undefined>();
  const [locating, setLocating] = useState(false);
  const [nationalIdFile, setNationalIdFile] = useState<File | null>(null);
  const [registrationCertFile, setRegistrationCertFile] = useState<File | null>(
    null,
  );
  const [acceptedTerms, setAcceptedTerms] = useState(false);
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (ready && profileReady && firebaseUser && profile && !loading) {
      router.replace(accountHomePath(profile));
    }
  }, [ready, profileReady, firebaseUser, profile, loading, router]);

  function useMyLocation() {
    if (!navigator.geolocation) {
      setError("Location is not available in this browser. Type the address instead.");
      return;
    }
    setLocating(true);
    setError("");
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const { latitude, longitude } = pos.coords;
        setShopLatitude(latitude);
        setShopLongitude(longitude);
        setShopLocation((current) =>
          current.trim()
            ? current
            : `${latitude.toFixed(5)}, ${longitude.toFixed(5)}`,
        );
        setLocating(false);
      },
      () => {
        setLocating(false);
        setError("Could not read your location. Type the shop address instead.");
      },
      { enableHighAccuracy: true, timeout: 12000 },
    );
  }

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError("");
    if (role === "seller") {
      if (!shopName.trim() || !shopLocation.trim()) {
        setError("Shop name and location are required.");
        return;
      }
      if (!nationalIdFile || !registrationCertFile) {
        setError("Upload your national ID and business registration certificate.");
        return;
      }
      if (!acceptedTerms) {
        setError("Sellers must accept the 10% commission terms to continue.");
        return;
      }
    }
    setLoading(true);
    try {
      const signedUp = await register(
        name.trim(),
        email.trim(),
        password,
        role,
        role === "seller" && nationalIdFile && registrationCertFile
          ? {
              shopName: shopName.trim(),
              shopLocation: shopLocation.trim(),
              shopLatitude,
              shopLongitude,
              nationalIdFile,
              registrationCertFile,
            }
          : undefined,
      );
      router.replace(accountHomePath(signedUp));
    } catch (err) {
      setError(err instanceof Error ? err.message : "Registration failed");
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="flex min-h-screen items-stretch justify-center bg-accent sm:items-center sm:p-6">
      <div className="flex w-full max-w-md flex-col overflow-hidden bg-accent sm:rounded-2xl sm:shadow-2xl">
        <div className="relative overflow-hidden px-6 pb-8 pt-12 text-center text-white sm:pt-10">
          <div className="pointer-events-none absolute -right-10 -top-10 h-32 w-32 rounded-full bg-white/10" />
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
          <p className="mt-2 text-sm text-white/70">Create your account</p>
        </div>

        <div className="flex flex-1 flex-col rounded-t-3xl bg-white px-6 pb-10 pt-8 sm:rounded-b-2xl sm:pb-8">
          <h1 className="font-display text-xl font-bold text-black">Join China Shop Sourcing</h1>
          <p className="mt-1 text-sm text-neutral-500">
            Register as a buyer or a seller
          </p>

          <form onSubmit={onSubmit} className="mt-6 space-y-3">
            <input
              className="input"
              placeholder="Full name"
              value={name}
              onChange={(e) => setName(e.target.value)}
              required
            />
            <input
              className="input"
              type="email"
              placeholder="Email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
            />
            <input
              className="input"
              type="password"
              placeholder="Password (min 6)"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              minLength={6}
              required
            />
            <select
              className="input"
              value={role}
              onChange={(e) => setRole(e.target.value as UserRole)}
            >
              <option value="user">Buyer</option>
              <option value="seller">Seller</option>
            </select>

            {role === "seller" && (
              <div className="space-y-3 rounded-xl border border-neutral-200 bg-neutral-50 p-3">
                <p className="text-xs font-semibold uppercase tracking-wide text-neutral-600">
                  Seller verification
                </p>
                <input
                  className="input bg-white"
                  placeholder="Shop name"
                  value={shopName}
                  onChange={(e) => setShopName(e.target.value)}
                  required
                />
                <div className="space-y-1">
                  <input
                    className="input bg-white"
                    placeholder="Shop location / address"
                    value={shopLocation}
                    onChange={(e) => setShopLocation(e.target.value)}
                    required
                  />
                  <button
                    type="button"
                    className="text-xs font-medium text-accent hover:underline"
                    onClick={useMyLocation}
                    disabled={locating}
                  >
                    {locating ? "Reading location…" : "Use my current location"}
                  </button>
                </div>
                <label className="block text-xs text-neutral-600">
                  National ID
                  <input
                    className="mt-1 block w-full text-sm"
                    type="file"
                    accept="image/*,.pdf,application/pdf"
                    onChange={(e) =>
                      setNationalIdFile(e.target.files?.[0] ?? null)
                    }
                    required
                  />
                </label>
                <label className="block text-xs text-neutral-600">
                  Business registration certificate
                  <input
                    className="mt-1 block w-full text-sm"
                    type="file"
                    accept="image/*,.pdf,application/pdf"
                    onChange={(e) =>
                      setRegistrationCertFile(e.target.files?.[0] ?? null)
                    }
                    required
                  />
                </label>
                <div className="rounded-lg border border-amber-200 bg-amber-50 p-3 text-xs leading-relaxed text-amber-950">
                  {SELLER_TERMS}
                </div>
                <label className="flex items-start gap-2 text-xs text-neutral-700">
                  <input
                    className="mt-0.5"
                    type="checkbox"
                    checked={acceptedTerms}
                    onChange={(e) => setAcceptedTerms(e.target.checked)}
                    required
                  />
                  <span>
                    I agree to the 10% system commission and submit my documents
                    for admin verification.
                  </span>
                </label>
              </div>
            )}

            {error && <p className="text-xs text-red-600">{error}</p>}
            <button type="submit" className="btn-primary w-full py-3" disabled={loading}>
              {loading
                ? role === "seller"
                  ? "Submitting…"
                  : "Creating…"
                : role === "seller"
                  ? "Submit for verification"
                  : "Register"}
            </button>
          </form>

          <p className="mt-6 text-center text-xs text-neutral-500">
            Already have an account?{" "}
            <Link href="/login/" className="font-semibold text-black underline">
              Sign in
            </Link>
          </p>
        </div>
      </div>
    </div>
  );
}
