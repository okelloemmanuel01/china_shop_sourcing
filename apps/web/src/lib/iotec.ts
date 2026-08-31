"use client";

import type { IotecPaymentStatus } from "@pikup/shared";
import { API_ROUTES, apiFetch } from "./api";

/**
 * IoTec payments run through the local China Shop Sourcing API + Postgres (`iotec_payments`).
 * Do not write Firebase `iotec_queue` / Cloud Functions here — that path needs Blaze.
 * Catalog/orders/shops stay on Firestore; only payment collection status is local DB.
 */

export type IotecQueueStatus =
  | "pending"
  | "processing"
  | "awaiting_payment"
  | "success"
  | "failed"
  | "timeout"
  | "error";

export type IotecPaymentResult = {
  id: string;
  status: IotecQueueStatus;
  transactionId?: string;
  iotecStatus?: string;
  payer?: string;
  error?: string;
  mock?: boolean;
};

export function isIotecSandbox(): boolean {
  return process.env.NEXT_PUBLIC_IOTEC_USE_SANDBOX === "true";
}

export function iotecTestPhone(): string {
  return process.env.NEXT_PUBLIC_IOTEC_TEST_PHONE || "0111777777";
}

export function normalizeUgPhone(raw: string): string {
  return raw.replace(/[\s\-()]/g, "").trim();
}

export async function startIotecPayment(input: {
  orderTrackingId: string;
  amount: number;
  customerPhone: string;
  customerName: string;
  userId?: number | null;
  paymentKind?: "product" | "delivery";
}): Promise<{ trackingId: string; mock?: boolean }> {
  const phone = normalizeUgPhone(input.customerPhone);
  if (!phone) throw new Error("Enter the Mobile Money phone number.");
  if (!input.amount || input.amount <= 0) {
    throw new Error("Invalid payment amount.");
  }

  const data = await apiFetch<{ trackingId?: string; mock?: boolean }>(
    API_ROUTES.iotecCollect,
    {
      method: "POST",
      body: JSON.stringify({
        order_tracking_id: input.orderTrackingId,
        amount: Math.round(input.amount),
        customer_phone: phone,
        customer_name: input.customerName,
        payment_kind: input.paymentKind ?? "product",
      }),
    },
  );

  return {
    trackingId: data.trackingId ?? input.orderTrackingId,
    mock: data.mock === true,
  };
}

export function subscribeIotecPayment(
  trackingId: string,
  cb: (result: IotecPaymentResult) => void,
): () => void {
  let active = true;
  const poll = async () => {
    if (!active) return;
    try {
      const data = await apiFetch<IotecPaymentStatus>(
        API_ROUTES.iotecStatus(trackingId),
      );
      cb({
        id: trackingId,
        status: String(data.status || "pending") as IotecQueueStatus,
        transactionId: data.transactionId,
        iotecStatus: data.iotecStatus,
        payer: data.payer,
        error: data.error,
        mock: data.mock === true,
      });
    } catch (err) {
      cb({
        id: trackingId,
        status: "error",
        error: err instanceof Error ? err.message : String(err),
      });
    }
  };
  poll();
  const timer = window.setInterval(poll, 3000);
  return () => {
    active = false;
    window.clearInterval(timer);
  };
}

export function waitForIotecPayment(
  trackingId: string,
  options?: { timeoutMs?: number },
): Promise<IotecPaymentResult> {
  const timeoutMs = options?.timeoutMs ?? 3.5 * 60 * 1000;
  return new Promise((resolve, reject) => {
    const timer = window.setTimeout(() => {
      unsub();
      reject(new Error("Payment timed out. Try Mobile Money again."));
    }, timeoutMs);

    const unsub = subscribeIotecPayment(trackingId, (result) => {
      if (
        result.status === "success" ||
        result.status === "failed" ||
        result.status === "timeout" ||
        result.status === "error"
      ) {
        window.clearTimeout(timer);
        unsub();
        resolve(result);
      }
    });
  });
}
