"use client";

import { FormEvent, useEffect, useState } from "react";
import {
  fetchAppSettings,
  saveAppSettings,
  type AppSettings,
} from "@/lib/adminData";
import { WITHDRAWAL_FEE_SUMMARY } from "@/lib/fees";

const defaults: AppSettings = {
  withdrawalFeePercent: 0,
  minWithdrawal: 5000,
  minWithdrawalUser: 15000,
};

export default function AdminSettingsPage() {
  const [form, setForm] = useState(defaults);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  useEffect(() => {
    fetchAppSettings()
      .then((s) =>
        setForm({
          withdrawalFeePercent: 0,
          minWithdrawal: s.minWithdrawal,
          minWithdrawalUser: s.minWithdrawalUser,
        }),
      )
      .catch((err) =>
        setError(err instanceof Error ? err.message : "Failed to load settings"),
      )
      .finally(() => setLoading(false));
  }, []);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    setMessage("");
    setError("");
    try {
      if (form.minWithdrawal < 0 || form.minWithdrawalUser < 0) {
        throw new Error("Amounts cannot be negative");
      }
      await saveAppSettings(form);
      setMessage("Settings saved.");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Save failed");
    } finally {
      setBusy(false);
    }
  }

  if (loading) {
    return <p className="text-sm text-neutral-500">Loading settings…</p>;
  }

  return (
    <div>
      <h1 className="font-display text-lg font-bold">Withdrawal settings</h1>
      <p className="mt-1 text-sm text-neutral-500">
        Withdrawal fees: {WITHDRAWAL_FEE_SUMMARY}.
      </p>

      <form onSubmit={onSubmit} className="card mt-4 max-w-lg space-y-4 p-4">
        <div>
          <p className="text-sm text-neutral-600">Withdrawal fee</p>
          <p className="mt-1 text-sm font-semibold leading-relaxed">
            {WITHDRAWAL_FEE_SUMMARY}
          </p>
          <p className="mt-1 text-xs text-neutral-400">
            Applied automatically. The user enters an amount and sees what they
            will receive.
          </p>
        </div>

        <label className="block text-sm">
          <span className="mb-1 block text-neutral-600">
            Minimum withdrawal — seller (UGX)
          </span>
          <input
            className="input"
            type="number"
            min={0}
            step={1}
            value={form.minWithdrawal}
            onChange={(e) =>
              setForm((f) => ({ ...f, minWithdrawal: Number(e.target.value) || 0 }))
            }
            required
          />
        </label>

        <label className="block text-sm">
          <span className="mb-1 block text-neutral-600">
            Minimum withdrawal — buyer / user (UGX)
          </span>
          <input
            className="input"
            type="number"
            min={0}
            step={1}
            value={form.minWithdrawalUser}
            onChange={(e) =>
              setForm((f) => ({
                ...f,
                minWithdrawalUser: Number(e.target.value) || 0,
              }))
            }
            required
          />
        </label>

        {message && <p className="text-sm text-green-700">{message}</p>}
        {error && <p className="text-sm text-red-600">{error}</p>}

        <button type="submit" className="btn-primary px-4 py-2 text-sm" disabled={busy}>
          {busy ? "Saving…" : "Save settings"}
        </button>
      </form>
    </div>
  );
}
