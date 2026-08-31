const IOTEC_AUTH_URL = "https://id.iotec.io/connect/token";
const IOTEC_BASE_URL = "https://pay.iotec.io/api";

let cachedToken: string | null = null;
let cachedExpiry = 0;

export type IotecConfig = {
  clientId: string;
  clientSecret: string;
  walletId: string;
  authScope: string;
  testPhone: string;
};

export function getIotecConfig(): IotecConfig {
  return {
    clientId: (process.env.IOTEC_CLIENT_ID || "").trim(),
    clientSecret: (process.env.IOTEC_CLIENT_SECRET || "").trim(),
    walletId: (process.env.IOTEC_WALLET_ID || "").trim(),
    authScope: (process.env.IOTEC_AUTH_SCOPE || "").trim(),
    testPhone: (process.env.IOTEC_TEST_PHONE || "0111777777").trim(),
  };
}

export function validateIotecConfig(cfg: IotecConfig): string | null {
  if (!cfg.clientId) return "IOTEC_CLIENT_ID is not configured.";
  if (!cfg.clientSecret) return "IOTEC_CLIENT_SECRET is not configured.";
  if (!cfg.walletId) return "IOTEC_WALLET_ID is not configured.";
  return null;
}

/** Mock only when explicitly enabled. Missing keys must fail, not fake-succeed. */
export function useIotecMock(): boolean {
  return process.env.IOTEC_MOCK === "1";
}

export function isIotecSandbox(): boolean {
  if (useIotecMock()) return true;
  return process.env.IOTEC_USE_SANDBOX === "true";
}

export function normalizeForMobileMoney(raw: string, testPhone: string): string {
  const digits = String(raw || "").replace(/[\s\-()]/g, "");
  const test = String(testPhone || "").replace(/[\s\-()]/g, "");
  if (isIotecSandbox()) {
    if (test && digits === test) return digits;
    if (/^0111\d{6,}$/.test(digits)) return digits;
  }
  let phone = digits;
  if (phone.startsWith("+")) phone = phone.slice(1);
  if (phone.startsWith("00")) phone = phone.slice(2);
  if (phone.startsWith("0") && phone.length >= 10) return `256${phone.slice(1)}`;
  if (phone.length === 9 && /^\d+$/.test(phone)) return `256${phone}`;
  if (phone.startsWith("256")) return phone;
  return phone;
}

async function requestToken(
  headers: Record<string, string>,
  body: Record<string, string>,
) {
  return fetch(IOTEC_AUTH_URL, {
    method: "POST",
    headers,
    body: new URLSearchParams(body).toString(),
  });
}

async function getAccessToken(cfg: IotecConfig): Promise<string> {
  if (cachedToken && Date.now() < cachedExpiry) return cachedToken;

  const scopesToTry = [cfg.authScope, ...(cfg.authScope ? [""] : [])];
  let lastStatus = 0;
  let lastText = "";

  for (const scope of scopesToTry) {
    let response = await requestToken(
      { "Content-Type": "application/x-www-form-urlencoded" },
      {
        client_id: cfg.clientId,
        client_secret: cfg.clientSecret,
        grant_type: "client_credentials",
        ...(scope ? { scope } : {}),
      },
    );

    if (response.status === 401 || response.status === 400) {
      const basic = Buffer.from(`${cfg.clientId}:${cfg.clientSecret}`).toString("base64");
      response = await requestToken(
        {
          "Content-Type": "application/x-www-form-urlencoded",
          Authorization: `Basic ${basic}`,
        },
        {
          grant_type: "client_credentials",
          ...(scope ? { scope } : {}),
        },
      );
    }

    if (response.ok) {
      const data = (await response.json()) as {
        access_token?: string;
        expires_in?: number;
      };
      if (!data.access_token) throw new Error("IoTec auth returned no access_token");
      const expiresIn = Number(data.expires_in || 300);
      cachedToken = data.access_token;
      cachedExpiry = Date.now() + Math.max(30, expiresIn - 60) * 1000;
      return cachedToken;
    }

    lastStatus = response.status;
    lastText = await response.text();
    if (!/invalid_scope|invalid scopes/i.test(lastText)) break;
  }

  throw new Error(
    `IoTec auth failed (${lastStatus}): ${lastText.slice(0, 280)}`,
  );
}

export async function iotecCollect(
  cfg: IotecConfig,
  input: { orderId: string; amount: number; customerPhone: string; customerName: string },
) {
  const token = await getAccessToken(cfg);
  const payer = normalizeForMobileMoney(input.customerPhone, cfg.testPhone);
  const body = {
    category: "MobileMoney",
    currency: "UGX",
    walletId: cfg.walletId,
    externalId: input.orderId,
    payer,
    payerName: input.customerName || "Customer",
    payerNote: `Payment for Order #${input.orderId}`,
    amount: Math.round(Number(input.amount) || 0),
    payeeNote: `China Shop Sourcing Order #${input.orderId}`,
    transactionChargesCategory: "ChargeWallet",
  };

  const response = await fetch(`${IOTEC_BASE_URL}/collections/collect`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });

  const text = await response.text();
  let data: Record<string, unknown> = {};
  try {
    data = text ? (JSON.parse(text) as Record<string, unknown>) : {};
  } catch {
    data = { raw: text };
  }

  if (response.status !== 200 && response.status !== 202) {
    throw new Error(
      `Collection failed (${response.status}): ${text.slice(0, 280) || "empty response"}`,
    );
  }

  return {
    id: data.id as string | undefined,
    status: data.status as string | undefined,
    externalId: (data.externalId as string | undefined) || input.orderId,
    payer,
  };
}

export async function iotecDisburse(
  cfg: IotecConfig,
  input: { reference: string; amount: number; payeePhone: string },
) {
  const token = await getAccessToken(cfg);
  const payee = normalizeForMobileMoney(input.payeePhone, cfg.testPhone);
  const body = {
    category: "MobileMoney",
    currency: "UGX",
    walletId: cfg.walletId,
    externalId: input.reference,
    payee,
    amount: Math.round(Number(input.amount) || 0),
    payerNote: "China Shop Sourcing Withdrawal",
    payeeNote: "Withdrawal from China Shop Sourcing",
  };

  const response = await fetch(`${IOTEC_BASE_URL}/disbursements/disburse`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });

  const text = await response.text();
  let data: Record<string, unknown> = {};
  try {
    data = text ? (JSON.parse(text) as Record<string, unknown>) : {};
  } catch {
    data = { raw: text };
  }

  if (response.status !== 200 && response.status !== 202) {
    throw new Error(
      `Disbursement failed (${response.status}): ${text.slice(0, 280) || "empty response"}`,
    );
  }

  return {
    id: data.id as string | undefined,
    status: data.status as string | undefined,
    externalId: (data.externalId as string | undefined) || input.reference,
    payee,
  };
}

export async function iotecGetDisbursementStatus(cfg: IotecConfig, requestId: string) {
  const token = await getAccessToken(cfg);
  const response = await fetch(`${IOTEC_BASE_URL}/disbursements/status/${requestId}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!response.ok) return null;
  return response.json() as Promise<{ status?: string } | null>;
}

export async function iotecGetStatus(cfg: IotecConfig, requestId: string) {
  const token = await getAccessToken(cfg);
  const response = await fetch(`${IOTEC_BASE_URL}/collections/status/${requestId}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!response.ok) return null;
  return response.json() as Promise<{ status?: string } | null>;
}

export function sleep(ms: number) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export async function pollIotecPayment(
  cfg: IotecConfig,
  transactionId: string,
  onStatus?: (status: string) => void | Promise<void>,
): Promise<{ status: "success" | "failed" | "timeout"; iotecStatus?: string; error?: string }> {
  const deadline = Date.now() + 3 * 60 * 1000;
  while (Date.now() < deadline) {
    await sleep(3000);
    const result = await iotecGetStatus(cfg, transactionId);
    const status = String(result?.status || "").toLowerCase();
    if (onStatus && result?.status) await onStatus(result.status);
    if (status === "success") {
      return { status: "success", iotecStatus: result?.status };
    }
    if (status === "failed" || status === "failure" || status === "cancelled") {
      return {
        status: "failed",
        iotecStatus: result?.status,
        error: `Payment ${result?.status}`,
      };
    }
  }
  return {
    status: "timeout",
    error: "Still waiting for Mobile Money PIN confirmation",
  };
}
