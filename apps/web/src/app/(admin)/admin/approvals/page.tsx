"use client";

import { useEffect, useMemo, useState } from "react";
import { KycDocPreview } from "@/components/KycDocPreview";
import {
  approveSeller,
  fetchSellerApplications,
  rejectSeller,
  type SellerApplication,
} from "@/lib/adminData";
import { useNotifications } from "@/lib/notifications";

export default function AdminApprovalsPage() {
  const { notifyLocal } = useNotifications();
  const [rows, setRows] = useState<SellerApplication[] | null>(null);
  const [error, setError] = useState("");
  const [filter, setFilter] = useState<"pending" | "approved" | "rejected" | "all">(
    "pending",
  );
  const [busyUid, setBusyUid] = useState("");
  const [rejectUid, setRejectUid] = useState("");
  const [rejectReason, setRejectReason] = useState("");

  async function load() {
    setError("");
    try {
      setRows(await fetchSellerApplications());
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed to load applications");
      setRows([]);
    }
  }

  useEffect(() => {
    void load();
    const timer = window.setInterval(() => void load(), 15000);
    return () => window.clearInterval(timer);
  }, []);

  const list = useMemo(() => {
    const all = rows ?? [];
    if (filter === "all") return all;
    return all.filter((r) => r.approvalStatus === filter);
  }, [rows, filter]);

  const pendingCount = (rows ?? []).filter((r) => r.approvalStatus === "pending").length;

  async function onApprove(app: SellerApplication) {
    setBusyUid(app.uid);
    setError("");
    try {
      await approveSeller(app);
      await load();
      notifyLocal({
        title: "Seller approved",
        body: `${app.shopName || app.name || "Seller"} can now list products.`,
        href: "/admin/approvals/",
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Approve failed");
    } finally {
      setBusyUid("");
    }
  }

  async function onReject(app: SellerApplication) {
    setBusyUid(app.uid);
    setError("");
    try {
      await rejectSeller(app.uid, rejectReason);
      setRejectUid("");
      setRejectReason("");
      await load();
      notifyLocal({
        title: "Seller rejected",
        body: `${app.shopName || app.name || "Seller"} was not approved.`,
        href: "/admin/approvals/",
      });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Reject failed");
    } finally {
      setBusyUid("");
    }
  }

  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="font-display text-lg font-bold">Seller approvals</h1>
          <p className="text-xs text-neutral-500">
            Review national ID, registration certificate, and shop location.
            {pendingCount ? ` ${pendingCount} pending.` : ""}
          </p>
        </div>
        <button
          type="button"
          className="rounded-lg border px-3 py-1.5 text-xs"
          onClick={() => void load()}
        >
          Refresh
        </button>
      </div>

      <div className="mt-4">
        <select
          className="input max-w-xs"
          value={filter}
          onChange={(e) =>
            setFilter(e.target.value as "pending" | "approved" | "rejected" | "all")
          }
        >
          <option value="pending">Pending</option>
          <option value="approved">Approved</option>
          <option value="rejected">Rejected</option>
          <option value="all">All applications</option>
        </select>
      </div>

      {rows === null && (
        <p className="mt-4 text-sm text-neutral-500">Loading applications…</p>
      )}
      {error && <p className="mt-4 text-sm text-red-600">{error}</p>}
      {rows && !list.length && !error && (
        <p className="mt-4 text-sm text-neutral-500">
          No {filter === "all" ? "" : filter} seller applications.
        </p>
      )}

      <ul className="mt-4 space-y-3">
        {list.map((app) => (
          <li key={app.uid} className="card space-y-3 p-4">
            <div className="flex flex-wrap items-start justify-between gap-2">
              <div>
                <p className="font-semibold">{app.shopName || app.name}</p>
                <p className="text-xs text-neutral-500">{app.email}</p>
                <p className="mt-1 text-sm text-neutral-700">
                  {app.shopLocation || "No location given"}
                </p>
              </div>
              <span className="rounded bg-neutral-100 px-2 py-1 text-xs capitalize">
                {app.approvalStatus}
              </span>
            </div>
            <div className="grid gap-3 sm:grid-cols-2">
              <KycDocPreview
                label="National ID"
                uid={app.uid}
                kind="national-id"
                url={app.nationalIdUrl}
                path={app.nationalIdPath}
              />
              <KycDocPreview
                label="Registration certificate"
                uid={app.uid}
                kind="registration-cert"
                url={app.registrationCertUrl}
                path={app.registrationCertPath}
              />
            </div>
            {app.approvalStatus === "rejected" && app.rejectionReason && (
              <p className="text-xs text-red-700">{app.rejectionReason}</p>
            )}
            {app.approvalStatus === "pending" && (
              <div className="flex flex-col gap-2 sm:flex-row sm:items-center">
                <button
                  type="button"
                  className="btn-primary px-4 py-2 text-sm"
                  disabled={busyUid === app.uid}
                  onClick={() => void onApprove(app)}
                >
                  {busyUid === app.uid ? "Saving…" : "Approve"}
                </button>
                {rejectUid === app.uid ? (
                  <div className="flex flex-1 flex-col gap-2 sm:flex-row">
                    <input
                      className="input"
                      placeholder="Reason (optional)"
                      value={rejectReason}
                      onChange={(e) => setRejectReason(e.target.value)}
                    />
                    <button
                      type="button"
                      className="rounded-lg border border-red-200 px-3 py-2 text-sm text-red-700"
                      disabled={busyUid === app.uid}
                      onClick={() => void onReject(app)}
                    >
                      Confirm reject
                    </button>
                    <button
                      type="button"
                      className="px-3 py-2 text-sm text-neutral-500"
                      onClick={() => {
                        setRejectUid("");
                        setRejectReason("");
                      }}
                    >
                      Cancel
                    </button>
                  </div>
                ) : (
                  <button
                    type="button"
                    className="rounded-lg border px-4 py-2 text-sm"
                    onClick={() => {
                      setRejectUid(app.uid);
                      setRejectReason("");
                    }}
                  >
                    Reject
                  </button>
                )}
              </div>
            )}
          </li>
        ))}
      </ul>
    </div>
  );
}
