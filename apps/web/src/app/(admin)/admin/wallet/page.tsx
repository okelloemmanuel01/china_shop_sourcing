"use client";

import { useCallback, useEffect, useState } from "react";
import { API_ROUTES, apiFetch } from "@/lib/api";
import { fetchWallet } from "@/lib/firestore";
import { WITHDRAWAL_FEE_SUMMARY, withdrawalBreakdown } from "@/lib/fees";
import { iotecTestPhone, isIotecSandbox, normalizeUgPhone } from "@/lib/iotec";
import { useAuth } from "@/lib/auth";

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

export default function AdminWalletPage() {
  const { profile } = useAuth();
  const [wallet, setWallet] = useState<WalletSummary | null>(null);
  const [withdrawals, setWithdrawals] = useState<WithdrawalRow[]>([]);
  const [settings, setSettings] = useState<Settings>({ minWithdrawal: 5000 });
  const [amount, setAmount] = useState("");
  const [phone, setPhone] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  const refresh = useCallback(async () => {
    const [w, list, s] = await Promise.all([
      fetchWallet().catch(() => null),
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
    setBusy(true);
    try {
      const result = await apiFetch<{
        ok: boolean;
        netAmount: number;
        phone: string;
        reference: string;
        status: string;
      }>(API_ROUTES.withdrawals, {
        method: "POST",
        body: JSON.stringify({ amount: requested, phone: momo }),
      });
      setMessage(
        `Withdrawal of UGX ${result.netAmount.toLocaleString()} to ${result.phone} is ${result.status}.`,
      );
      setAmount("");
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
      <h1 className="font-display text-lg font-bold">Admin wallet</h1>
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
          Withdrawal fees: {WITHDRAWAL_FEE_SUMMARY}. Enter the amount you want
          to withdraw to see what you will receive.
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
        {preview.requested > 0 && (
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
        <button type="submit" className="btn-primary w-full text-sm" disabled={busy}>
          {busy ? "Sending…" : "Withdraw"}
        </button>
      </form>

      {withdrawals.length > 0 && (
        <div className="mt-4">
          <h2 className="text-sm font-semibold">Your withdrawals</h2>
          <ul className="mt-2 space-y-2">
            {withdrawals.map((w) => (
              <li key={w.id} className="card flex justify-between gap-3 p-3 text-xs">
                <div>
                  <p className="font-semibold">
                    UGX {w.netAmount.toLocaleString()} → {w.phone}
                  </p>
                  <p className="text-neutral-500">
                    {w.reference ?? w.id} · {new Date(w.createdAt).toLocaleString()}
                  </p>
                </div>
                <span className="capitalize text-neutral-700">{w.status}</span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  );
}
