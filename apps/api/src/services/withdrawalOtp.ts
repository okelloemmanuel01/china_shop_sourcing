import { createHash, randomInt, timingSafeEqual } from "node:crypto";
import fs from "node:fs";
import path from "node:path";

export const WITHDRAWAL_OTP_TTL_MS = 60_000;
const RESEND_COOLDOWN_MS = 15_000;
const MAX_ATTEMPTS = 5;

type OtpRecord = {
  userId: number;
  uid: string;
  email: string;
  hash: string;
  amount: number;
  phone: string;
  expiresAt: number;
  sentAt: number;
  attempts: number;
};

const filePath = path.join(
  process.cwd(),
  "data",
  "withdrawal-otps.json",
);

const memory = new Map<string, OtpRecord>();

function secret(): string {
  return (
    process.env.WITHDRAWAL_OTP_SECRET ||
    process.env.FIREBASE_PRIVATE_KEY ||
    "chinashop-withdrawal-otp"
  );
}

function keyFor(userId: number): string {
  return String(userId);
}

function hashCode(userId: number, code: string): string {
  return createHash("sha256")
    .update(`${userId}:${code}:${secret()}`)
    .digest("hex");
}

function loadDisk() {
  if (memory.size > 0) return;
  try {
    const raw = fs.readFileSync(filePath, "utf8");
    const parsed = JSON.parse(raw) as Record<string, OtpRecord>;
    for (const [key, value] of Object.entries(parsed)) {
      if (value?.expiresAt > Date.now()) memory.set(key, value);
    }
  } catch {
    // first run
  }
}

function saveDisk() {
  try {
    fs.mkdirSync(path.dirname(filePath), { recursive: true });
    const obj: Record<string, OtpRecord> = {};
    for (const [key, value] of memory.entries()) {
      if (value.expiresAt > Date.now()) obj[key] = value;
    }
    fs.writeFileSync(filePath, JSON.stringify(obj));
  } catch (err) {
    console.warn("Could not persist withdrawal OTPs:", err);
  }
}

function equalHash(a: string, b: string): boolean {
  const left = Buffer.from(a);
  const right = Buffer.from(b);
  if (left.length !== right.length) return false;
  return timingSafeEqual(left, right);
}

export function createWithdrawalOtp(input: {
  userId: number;
  uid: string;
  email: string;
  amount: number;
  phone: string;
}): { code: string; expiresAt: number; email: string } {
  loadDisk();
  const key = keyFor(input.userId);
  const existing = memory.get(key);
  if (existing && Date.now() - existing.sentAt < RESEND_COOLDOWN_MS) {
    const wait = Math.ceil(
      (RESEND_COOLDOWN_MS - (Date.now() - existing.sentAt)) / 1000,
    );
    throw new Error(`Wait ${wait}s before requesting another code.`);
  }
  const code = String(randomInt(0, 1_000_000)).padStart(6, "0");
  const now = Date.now();
  memory.set(key, {
    userId: input.userId,
    uid: input.uid,
    email: input.email,
    hash: hashCode(input.userId, code),
    amount: input.amount,
    phone: input.phone,
    expiresAt: now + WITHDRAWAL_OTP_TTL_MS,
    sentAt: now,
    attempts: 0,
  });
  saveDisk();
  return {
    code,
    expiresAt: now + WITHDRAWAL_OTP_TTL_MS,
    email: input.email,
  };
}

export function consumeWithdrawalOtp(input: {
  userId: number;
  code: string;
  amount: number;
  phone: string;
}): void {
  loadDisk();
  const key = keyFor(input.userId);
  const record = memory.get(key);
  if (!record) {
    throw new Error("Request a verification code first.");
  }
  if (Date.now() > record.expiresAt) {
    memory.delete(key);
    saveDisk();
    throw new Error("That code expired. Request a new one.");
  }
  if (record.amount !== input.amount || record.phone !== input.phone) {
    throw new Error(
      "Amount or phone changed. Request a new verification code.",
    );
  }
  record.attempts += 1;
  if (record.attempts > MAX_ATTEMPTS) {
    memory.delete(key);
    saveDisk();
    throw new Error("Too many attempts. Request a new code.");
  }
  const submitted = String(input.code || "").replace(/\s/g, "");
  if (!/^\d{6}$/.test(submitted) || !equalHash(record.hash, hashCode(input.userId, submitted))) {
    saveDisk();
    throw new Error("Invalid verification code.");
  }
  memory.delete(key);
  saveDisk();
}
