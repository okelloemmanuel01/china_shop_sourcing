"use client";

import { useEffect, useMemo, useState } from "react";
import {
  approveWithdrawal,
  fetchWithdrawals,
  rejectWithdrawal,
  type WithdrawalRecord,
} from "@/lib/adminData";
import { WITHDRAWAL_FEE_SUMMARY } from "@/lib/fees";
import { useNotifications } from "@/lib/notifications";

export default function AdminWithdrawalsPage() {
  const { notifyLocal } = useNotifications();
  const [rows, setRows] = useState<WithdrawalRecord[] | null>(null);
  const [error, setError] = useState("");
  const [statusFilter, setStatusFilter] = useState("pending");
  const [busyId, setBusyId] = useState("");

  async function load() {
    setError("");
    try {
      setRows(await fetchWithdrawals());
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to load withdrawals");
      setRows([]);
    }
  }

  useEffect(() => {
    void load();
    const timer = window.setInterval(() => void load(), 12000);
    return () => window.clearInterval(timer);
  }, []);

  const pending = useMemo(
    () => (rows ?? []).filter((r) => r.status === "pending"),
    [rows],
  );

  const filtered = useMemo(() => {
    const list = rows ?? [];
    if (statusFilter === "all") return list;
    return list.filter((r) => r.status === statusFilter);
  }, [rows, statusFilter]);

  async function onApprove(id: string) {
    setBusyId(id);
    setError("");
    try {
      await approveWithdrawal(id);
      await load();
      notifyLocal({
        title: "Withdrawal approved",
        body: "The seller will receive the payout.",
        href: "/admin/withdrawals/",
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Approve failed");
    } finally {
      setBusyId("");
    }
  }

  async function onReject(id: string) {
    setBusyId(id);
    setError("");
    try {
      await rejectWithdrawal(id);
      await load();
      notifyLocal({
        title: "Withdrawal rejected",
        body: "The request was declined and the seller was notified.",
        href: "/admin/withdrawals/",
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Reject failed");
    } finally {
      setBusyId("");
    }
  }

  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="font-display text-lg font-bold">Withdrawals</h1>
          <p className="text-xs text-neutral-500">
            Seller requests wait for email confirmation, then your approval. Fees
            are {WITHDRAWAL_FEE_SUMMARY}.
          </p>
        </div>
        <button type="button" className="rounded-lg border px-3 py-1.5 text-xs" onClick={() => void load()}>
          Refresh
        </button>
      </div>

      <div className="mt-4 grid gap-3 sm:grid-cols-3">
        <div className="card p-3">
          <p className="text-xs text-neutral-500">Awaiting approval</p>
          <p className="text-xl font-bold">{pending.length}</p>
        </div>
        <div className="card p-3">
          <p className="text-xs text-neutral-500">All requests</p>
          <p className="text-xl font-bold">{(rows ?? []).length}</p>
        </div>
        <div className="card p-3">
          <p className="text-xs text-neutral-500">Withdrawal fee</p>
          <p className="text-xs leading-snug font-semibold">{WITHDRAWAL_FEE_SUMMARY}</p>
        </div>
      </div>

      {pending.length > 0 && statusFilter !== "pending" && (
        <div className="mt-4">
          <h2 className="text-sm font-semibold">Needs approval</h2>
          <ul className="mt-2 space-y-2">
            {pending.map((r) => (
              <WithdrawalCard
                key={r.id}
                row={r}
                busy={busyId === r.id}
                onApprove={() => void onApprove(r.id)}
                onReject={() => void onReject(r.id)}
              />
            ))}
          </ul>
        </div>
      )}

      <div className="mt-4">
        <select
          className="input max-w-xs"
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value)}
        >
          <option value="pending">Pending approval</option>
          <option value="all">All statuses</option>
          <option value="processing">Processing</option>
          <option value="completed">Completed</option>
          <option value="rejected">Rejected</option>
          <option value="failed">Failed</option>
        </select>
      </div>

      {rows === null && (
        <p className="mt-4 text-sm text-neutral-500">Loading withdrawals…</p>
      )}
      {error && <p className="mt-4 text-sm text-red-600">{error}</p>}
      {rows && !filtered.length && !error && (
        <p className="mt-4 text-sm text-neutral-500">
          No {statusFilter === "all" ? "" : statusFilter} withdrawals.
        </p>
      )}

      <ul className="mt-4 space-y-2">
        {filtered.map((r) => (
          <WithdrawalCard
            key={r.id}
            row={r}
            busy={busyId === r.id}
            onApprove={() => void onApprove(r.id)}
            onReject={() => void onReject(r.id)}
          />
        ))}
      </ul>
    </div>
  );
}

function WithdrawalCard({
  row,
  busy,
  onApprove,
  onReject,
}: {
  row: WithdrawalRecord;
  busy: boolean;
  onApprove: () => void;
  onReject: () => void;
}) {
  const pending = row.status === "pending";
  return (
    <li className="card p-3 text-sm">
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div>
          <p className="font-semibold">
            Requested UGX {row.amount.toLocaleString()}
          </p>
          <p className="text-xs text-neutral-500">
            Fee UGX {row.fee.toLocaleString()} → pays UGX{" "}
            {row.netAmount.toLocaleString()}
          </p>
          <p className="text-xs text-neutral-500">
            {row.userName || row.userEmail || `User #${row.userId}`}
            {row.userRole ? ` · ${row.userRole}` : ""} · {row.phone || "No phone"}
          </p>
          <p className="text-xs text-neutral-400">
            {row.createdAt ? new Date(row.createdAt).toLocaleString() : "—"}
            {row.reference ? ` · Ref ${row.reference}` : ""}
          </p>
          {pending && (
            <p className="mt-1 text-[11px] font-medium text-emerald-700">
              Seller confirmed this request with an email code.
            </p>
          )}
        </div>
        <span className="rounded bg-neutral-100 px-2 py-1 text-xs capitalize">
          {pending ? "Awaiting approval" : row.status}
        </span>
      </div>
      {pending && (
        <div className="mt-3 flex gap-2">
          <button
            type="button"
            className="btn-primary px-4 py-2 text-xs"
            disabled={busy}
            onClick={onApprove}
          >
            {busy ? "Saving…" : "Approve"}
          </button>
          <button
            type="button"
            className="rounded-lg border border-red-200 px-4 py-2 text-xs text-red-700"
            disabled={busy}
            onClick={onReject}
          >
            Reject
          </button>
        </div>
      )}
    </li>
  );
}
