"use client";

import { useEffect, useRef, useState } from "react";
import {
  iotecTestPhone,
  isIotecSandbox,
  startIotecPayment,
  subscribeIotecPayment,
  type IotecPaymentResult,
} from "@/lib/iotec";

type Props = {
  amount: number;
  customerName: string;
  defaultPhone: string;
  orderTrackingId: string;
  userId?: number | null;
  paymentKind?: "product" | "delivery";
  onPaid: (result: IotecPaymentResult) => Promise<void> | void;
  onCancel: () => void;
};

export function IoTecPaymentPanel({
  amount,
  customerName,
  defaultPhone,
  orderTrackingId,
  userId,
  paymentKind = "product",
  onPaid,
  onCancel,
}: Props) {
  const sandbox = isIotecSandbox();
  const [momoPhone, setMomoPhone] = useState(
    sandbox ? iotecTestPhone() : defaultPhone,
  );
  const [queueId, setQueueId] = useState<string>();
  const [paymentMock, setPaymentMock] = useState(false);
  const [status, setStatus] = useState<IotecPaymentResult | null>(null);
  const [loading, setLoading] = useState(false);
  const [finishing, setFinishing] = useState(false);
  const [error, setError] = useState("");
  const paidOnce = useRef(false);

  useEffect(() => {
    if (!queueId) return;
    return subscribeIotecPayment(queueId, (result) => {
      setStatus(result);
      if (result.status === "success" && !paidOnce.current) {
        if (result.mock && !sandbox) {
          setError(
            "Payment is in server test mode — no Mobile Money prompt was sent to the phone. Configure live IoTec keys on the server.",
          );
          return;
        }
        paidOnce.current = true;
        setFinishing(true);
        Promise.resolve(onPaid(result))
          .catch((err) => {
            paidOnce.current = false;
            setError(err instanceof Error ? err.message : String(err));
          })
          .finally(() => setFinishing(false));
      }
    });
  }, [queueId, onPaid, sandbox]);

  async function payNow() {
    setError("");
    setLoading(true);
    setStatus(null);
    try {
      const started = await startIotecPayment({
        orderTrackingId,
        amount,
        customerPhone: momoPhone,
        customerName,
        userId,
        paymentKind,
      });
      setPaymentMock(Boolean(started.mock));
      setQueueId(started.trackingId);
    } catch (err) {
      const raw = err instanceof Error ? err.message : "Could not start payment";
      setError(
        /Sign in to continue|fetch failed|Failed to fetch|Could not reach/i.test(raw)
          ? "Could not reach the payments API. Check NEXT_PUBLIC_API_URL and that the API is running."
          : raw,
      );
    } finally {
      setLoading(false);
    }
  }

  const waiting =
    !!queueId &&
    status != null &&
    ["pending", "processing", "awaiting_payment"].includes(status.status);

  const failed =
    status?.status === "failed" ||
    status?.status === "timeout" ||
    status?.status === "error";

  return (
    <div className="fixed inset-0 z-[85] flex items-end justify-center bg-black/60 p-0 sm:items-center sm:p-4">
      <div className="max-h-[92vh] w-full max-w-md overflow-y-auto rounded-t-3xl bg-white p-5 shadow-2xl sm:rounded-2xl sm:p-6">
        <div className="mb-4 flex items-start justify-between gap-3">
          <div>
            <p className="text-[10px] font-semibold uppercase tracking-widest text-green-700">
              ioTec Pay
            </p>
            <h2 className="font-display text-xl font-bold">Mobile Money</h2>
            <p className="mt-1 text-xs text-neutral-500">
              Pay UGX {amount.toLocaleString()} before delivery
            </p>
          </div>
          <button
            type="button"
            onClick={onCancel}
            className="rounded-lg px-2 py-1 text-sm text-neutral-500 hover:bg-neutral-100"
          >
            ✕
          </button>
        </div>

        <div className="rounded-xl border border-green-200 bg-green-50 p-4">
          <p className="text-sm font-bold text-green-900">Order {orderTrackingId}</p>
          {sandbox && (
            <p className="mt-1 text-[11px] text-green-800">
              Sandbox mode — use test phone {iotecTestPhone()}
            </p>
          )}
          {paymentMock && !sandbox && (
            <p className="mt-1 text-[11px] font-semibold text-amber-800">
              Server test mode — this will not send a MoMo prompt to the customer phone.
            </p>
          )}
        </div>

        <label className="mt-4 block text-xs font-semibold">
          MoMo phone number
          <input
            className="input mt-1"
            type="tel"
            value={momoPhone}
            onChange={(e) => setMomoPhone(e.target.value)}
            disabled={waiting || finishing || status?.status === "success"}
            placeholder="07… or 256…"
            required
          />
        </label>

        {status && (
          <div className="mt-4 rounded-xl bg-neutral-50 p-3 text-xs">
            <p className="flex justify-between">
              <span className="text-neutral-500">Status</span>
              <span className="font-bold capitalize">
                {(status.iotecStatus || status.status).replaceAll("_", " ")}
              </span>
            </p>
            {status.transactionId && (
              <p className="mt-1 flex justify-between gap-3">
                <span className="text-neutral-500">Txn</span>
                <span className="truncate font-mono text-[10px]">
                  {status.transactionId}
                </span>
              </p>
            )}
            {waiting && (
              <p className="mt-3 text-neutral-600">
                Check your phone and enter your Mobile Money PIN. We’ll create
                the order automatically when payment succeeds.
              </p>
            )}
          </div>
        )}

        {(error || status?.error) && (
          <p className="mt-3 rounded-lg bg-red-50 p-2 text-xs text-red-700">
            {error || status?.error}
          </p>
        )}

        {!waiting && status?.status !== "success" && (
          <button
            type="button"
            className="btn-primary mt-4 w-full py-3"
            disabled={loading || finishing}
            onClick={payNow}
          >
            {loading
              ? "Sending payment request…"
              : failed
                ? "Try Mobile Money again"
                : "Pay with Mobile Money"}
          </button>
        )}

        {(waiting || finishing) && (
          <div className="mt-4 flex items-center justify-center gap-2 rounded-xl bg-black py-3 text-sm font-semibold text-white">
            <span className="h-4 w-4 animate-spin rounded-full border-2 border-white/30 border-t-white" />
            {finishing ? "Creating order…" : "Waiting for MoMo PIN…"}
          </div>
        )}

        <button
          type="button"
          className="mt-2 w-full py-2 text-xs text-neutral-500"
          onClick={onCancel}
          disabled={finishing}
        >
          Cancel
        </button>
      </div>
    </div>
  );
}
