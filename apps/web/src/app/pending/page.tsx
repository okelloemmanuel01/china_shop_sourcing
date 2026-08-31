"use client";

import { useEffect } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { accountHomePath, isSellerAwaitingApproval, useAuth } from "@/lib/auth";
import { PikUpLoading } from "@/components/PikUpLoading";

export default function SellerPendingPage() {
  const { ready, firebaseUser, profile, profileReady, logout, refreshProfile } = useAuth();
  const router = useRouter();

  useEffect(() => {
    if (!ready) return;
    if (!firebaseUser) {
      router.replace("/login/");
      return;
    }
    if (!profileReady || !profile) return;
    if (!isSellerAwaitingApproval(profile)) {
      router.replace(accountHomePath(profile));
    }
  }, [ready, firebaseUser, profile, profileReady, router]);

  if (!ready || !profileReady || !firebaseUser || !profile) {
    return <PikUpLoading fullScreen label="Loading your application…" />;
  }

  const rejected = profile.approvalStatus === "rejected";

  return (
    <div className="flex min-h-screen items-center justify-center bg-accent p-4">
      <div className="w-full max-w-md rounded-2xl bg-white p-6 shadow-xl">
        <p className="font-display text-xl font-bold text-black">
          {rejected ? "Application not approved" : "Verification in progress"}
        </p>
        <p className="mt-2 text-sm leading-relaxed text-neutral-600">
          {rejected
            ? "An admin reviewed your seller application and did not approve it."
            : "Thanks for registering as a seller. An admin will verify your national ID, business certificate, and shop location before your shop goes live."}
        </p>
        {rejected && profile.rejectionReason && (
          <p className="mt-3 rounded-lg bg-red-50 p-3 text-sm text-red-800">
            {profile.rejectionReason}
          </p>
        )}
        <dl className="mt-5 space-y-2 text-sm">
          {profile.shopName && (
            <div>
              <dt className="text-xs text-neutral-500">Shop</dt>
              <dd className="font-medium">{profile.shopName}</dd>
            </div>
          )}
          {profile.shopLocation && (
            <div>
              <dt className="text-xs text-neutral-500">Location</dt>
              <dd className="font-medium">{profile.shopLocation}</dd>
            </div>
          )}
          <div>
            <dt className="text-xs text-neutral-500">Status</dt>
            <dd className="font-medium capitalize">
              {profile.approvalStatus ?? "pending"}
            </dd>
          </div>
        </dl>
        <p className="mt-4 text-xs text-neutral-500">
          Commission: 10% of each sale after approval.
        </p>
        <div className="mt-6 flex flex-col gap-2">
          <button
            type="button"
            className="btn-primary py-2.5"
            onClick={() => void refreshProfile()}
          >
            Check status
          </button>
          <Link
            href="/home/"
            className="rounded-lg border border-neutral-200 py-2.5 text-center text-sm font-medium"
          >
            Browse as a customer
          </Link>
          <button
            type="button"
            className="py-2 text-sm text-neutral-500 hover:underline"
            onClick={() => void logout()}
          >
            Sign out
          </button>
        </div>
      </div>
    </div>
  );
}
