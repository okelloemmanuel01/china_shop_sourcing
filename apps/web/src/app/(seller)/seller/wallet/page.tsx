"use client";

import { useCallback, useEffect, useState } from "react";
import { API_ROUTES, apiFetch } from "@/lib/api";
import { fetchWallet } from "@/lib/firestore";
import { MAX_WITHDRAWAL, WITHDRAWAL_FEE_SUMMARY, withdrawalBreakdown } from "@/lib/fees";
import { iotecTestPhone, isIotecSandbox, normalizeUgPhone } from "@/lib/iotec";
import { useAuth } from "@/lib/auth";
import { useNotifications } from "@/lib/notifications";

type WalletSummary = {
  balance: number;
  totalEarned: number;
  totalWithdrawn: number;
};

type WithdrawalRow = {
  id: string;
  amount: number;
  fee: number;
  netAmount: number;
  phone: string;
  status: string;
  reference?: string;
  createdAt: string;
};

type Settings = {
  minWithdrawal: number;
};

export default function SellerWalletPage() {
  const { profile } = useAuth();
  const { notifyLocal } = useNotifications();
  const [wallet, setWallet] = useState<WalletSummary | null>(null);
  const [withdrawals, setWithdrawals] = useState<WithdrawalRow[]>([]);
  const [settings, setSettings] = useState<Settings>({ minWithdrawal: 5000 });
  const [amount, setAmount] = useState("");
  const [phone, setPhone] = useState("");
  const [code, setCode] = useState("");
  const [codeEmail, setCodeEmail] = useState("");
  const [expiresAt, setExpiresAt] = useState(0);
  const [secondsLeft, setSecondsLeft] = useState(0);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  const refresh = useCallback(async () => {
    const [w, list, s] = await Promise.all([
      fetchWallet(),
      apiFetch<WithdrawalRow[]>(API_ROUTES.withdrawalsMe).catch(() => []),
      apiFetch<Settings>(API_ROUTES.settings).catch(() => ({
        minWithdrawal: 5000,
      })),
    ]);
    setWallet(w);
    setWithdrawals(list);
    setSettings({ minWithdrawal: Number(s.minWithdrawal) || 5000 });
  }, []);

  useEffect(() => {
    refresh().catch(() => setWallet(null));
    if (profile?.phone) setPhone(profile.phone);
    else if (isIotecSandbox()) setPhone(iotecTestPhone());
  }, [refresh, profile?.phone]);

  useEffect(() => {
    if (!expiresAt) {
      setSecondsLeft(0);
      return;
    }
    function tick() {
      const left = Math.max(0, Math.ceil((expiresAt - Date.now()) / 1000));
      setSecondsLeft(left);
      if (left === 0) setExpiresAt(0);
    }
    tick();
    const timer = window.setInterval(tick, 250);
    return () => window.clearInterval(timer);
  }, [expiresAt]);

  async function sendCode() {
    setError("");
    setMessage("");
    const { requested } = withdrawalBreakdown(amount);
    const momo = normalizeUgPhone(phone);
    if (!requested) {
      setError("Enter a withdrawal amount");
      return;
    }
    if (!momo) {
      setError("Enter your Mobile Money number");
      return;
    }
    setBusy(true);
    try {
      const result = await apiFetch<{
        ok: boolean;
        email: string;
        expiresInSeconds: number;
      }>(API_ROUTES.withdrawalsOtp, {
        method: "POST",
        body: JSON.stringify({ amount: requested, phone: momo }),
      });
      setCode("");
      setCodeEmail(result.email);
      setExpiresAt(Date.now() + (result.expiresInSeconds || 60) * 1000);
      setMessage(`Code sent to ${result.email}. It expires in 1 minute.`);
      notifyLocal({
        title: "Verification code sent",
        body: `Check ${result.email}. The code expires in 1 minute.`,
        href: "/seller/wallet/",
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not send code");
    } finally {
      setBusy(false);
    }
  }

  async function submitWithdraw(e: React.FormEvent) {
    e.preventDefault();
    setError("");
    setMessage("");
    const { requested } = withdrawalBreakdown(amount);
    const momo = normalizeUgPhone(phone);
    if (!requested) {
      setError("Enter a withdrawal amount");
      return;
    }
    if (!momo) {
      setError("Enter your Mobile Money number");
      return;
    }
    if (!expiresAt || secondsLeft <= 0) {
      setError("Request a verification code first. Codes expire after 1 minute.");
      return;
    }
    if (!/^\d{6}$/.test(code.trim())) {
      setError("Enter the 6-digit code from your email.");
      return;
    }
    setBusy(true);
    try {
      const result = await apiFetch<{
        ok: boolean;
        netAmount: number;
        fee: number;
        phone: string;
        reference: string;
        status: string;
      }>(API_ROUTES.withdrawals, {
        method: "POST",
        body: JSON.stringify({
          amount: requested,
          phone: momo,
          code: code.trim(),
        }),
      });
      const body =
        result.status === "pending"
          ? `Request sent for admin approval. You will receive UGX ${result.netAmount.toLocaleString()} after the withdrawal fee.`
          : `Withdrawal of UGX ${result.netAmount.toLocaleString()} to ${result.phone} is ${result.status}.`;
      setMessage(body);
      notifyLocal({
        title: "Withdrawal submitted",
        body,
        href: "/seller/wallet/",
      });
      setAmount("");
      setCode("");
      setCodeEmail("");
      setExpiresAt(0);
      await refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Withdrawal failed");
    } finally {
      setBusy(false);
    }
  }

  const preview = withdrawalBreakdown(amount);

  return (
    <div>
      <h1 className="font-display text-lg font-bold">Wallet</h1>
      <div className="card mt-4 p-5">
        <p className="text-xs text-neutral-500">Available balance</p>
        <p className="mt-1 text-3xl font-bold">
          UGX {(wallet?.balance ?? 0).toLocaleString()}
        </p>
        <div className="mt-4 grid grid-cols-2 gap-3 text-sm">
          <div>
            <p className="text-neutral-500">Total earned</p>
            <p className="font-semibold">
              UGX {(wallet?.totalEarned ?? 0).toLocaleString()}
            </p>
          </div>
          <div>
            <p className="text-neutral-500">Withdrawn</p>
            <p className="font-semibold">
              UGX {(wallet?.totalWithdrawn ?? 0).toLocaleString()}
            </p>
          </div>
        </div>
      </div>

      <form onSubmit={submitWithdraw} className="card mt-4 space-y-3 p-5">
        <h2 className="font-display text-base font-bold">Withdraw to MoMo</h2>
        <p className="text-xs text-neutral-500">
          Withdrawal fees: {WITHDRAWAL_FEE_SUMMARY}. We email a 6-digit code
          that expires in 1 minute. After you confirm, an admin must approve
          the payout.
        </p>
        <label className="block text-xs font-medium text-neutral-700">
          Amount to withdraw (UGX)
          <input
            className="input mt-1"
            inputMode="numeric"
            placeholder={`Min ${settings.minWithdrawal.toLocaleString()}`}
            value={amount}
            onChange={(e) => setAmount(e.target.value)}
          />
        </label>
        {preview.maxExceeded && (
          <p className="text-xs text-red-600">
            Maximum withdrawal is UGX {MAX_WITHDRAWAL.toLocaleString()}
          </p>
        )}
        {preview.requested > 0 && !preview.maxExceeded && (
          <div className="rounded-lg bg-neutral-50 p-3 text-sm">
            <p>
              Fee:{" "}
              <span className="font-semibold">UGX {preview.fee.toLocaleString()}</span>
            </p>
            <p className="mt-1">
              You will receive:{" "}
              <span className="font-semibold">UGX {preview.net.toLocaleString()}</span>
            </p>
          </div>
        )}
        <label className="block text-xs font-medium text-neutral-700">
          Mobile Money number
          <input
            className="input mt-1"
            inputMode="tel"
            placeholder={isIotecSandbox() ? iotecTestPhone() : "07XXXXXXXX"}
            value={phone}
            onChange={(e) => setPhone(e.target.value)}
          />
        </label>
        {error && <p className="text-xs text-red-600">{error}</p>}
        {message && <p className="text-xs text-emerald-700">{message}</p>}
        <div className="rounded-xl border border-neutral-200 p-3">
          <p className="text-xs font-medium text-neutral-700">
            Email verification code
          </p>
          <p className="mt-1 text-[11px] text-neutral-500">
            {codeEmail
              ? `Sent to ${codeEmail}. ${
                  secondsLeft > 0
                    ? `Expires in ${secondsLeft}s.`
                    : "Expired — send a new code."
                }`
              : "Send a code to your seller email, then enter it below."}
          </p>
          <div className="mt-2 flex flex-col gap-2 sm:flex-row">
            <input
              className="input tracking-[0.3em]"
              inputMode="numeric"
              maxLength={6}
              placeholder="000000"
              value={code}
              onChange={(e) =>
                setCode(e.target.value.replace(/\D/g, "").slice(0, 6))
              }
              disabled={busy}
            />
            <button
              type="button"
              className="rounded-lg border px-3 py-2 text-xs font-semibold"
              disabled={busy}
              onClick={() => void sendCode()}
            >
              {busy && !code ? "Sending…" : secondsLeft > 0 ? "Resend code" : "Send code"}
            </button>
          </div>
        </div>
        <button type="submit" className="btn-primary w-full text-sm" disabled={busy}>
          {busy ? "Confirming…" : "Confirm withdrawal"}
        </button>
      </form>

      {withdrawals.length > 0 && (
        <div className="mt-4">
          <h2 className="text-sm font-semibold">Recent withdrawals</h2>
          <ul className="mt-2 space-y-2">
            {withdrawals.map((w) => (
              <li key={w.id} className="card flex justify-between gap-3 p-3 text-xs">
                <div>
                  <p className="font-semibold">
                    UGX {w.netAmount.toLocaleString()} → {w.phone}
                  </p>
                  <p className="text-neutral-500">
                    Requested UGX {w.amount.toLocaleString()} · fee UGX{" "}
                    {w.fee.toLocaleString()}
                  </p>
                  <p className="text-neutral-500">
                    {w.reference ?? w.id} · {new Date(w.createdAt).toLocaleString()}
                  </p>
                </div>
                <span className="capitalize text-neutral-700">
                  {w.status === "pending" ? "Awaiting approval" : w.status}
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  );
}
