"use client";

import {
  getBlob,
  getDownloadURL,
  getStorage,
  listAll,
  ref,
  uploadBytes,
} from "firebase/storage";
import { getFirebaseApp } from "./firebase";

const MAX_FILE_BYTES = 4 * 1024 * 1024;
const KYC_KINDS = ["national-id", "registration-cert"] as const;

export type KycKind = (typeof KYC_KINDS)[number];

export type KycUpload = {
  url: string;
  path: string;
};

export type KycDisplay = {
  url: string;
  mime: string;
  revoke?: () => void;
};

function safeExt(file: File): string {
  const fromName = file.name.split(".").pop()?.toLowerCase() ?? "";
  if (fromName === "jpeg") return "jpg";
  if (/^[a-z0-9]{1,8}$/.test(fromName)) return fromName;
  if (file.type === "application/pdf") return "pdf";
  if (file.type === "image/jpeg") return "jpg";
  if (file.type.startsWith("image/")) return file.type.split("/")[1] || "jpg";
  return "bin";
}

function isPdfFile(file: File): boolean {
  return (
    file.type === "application/pdf" || file.name.toLowerCase().endsWith(".pdf")
  );
}

async function prepareKycFile(file: File): Promise<File> {
  if (isPdfFile(file)) return file;
  if (typeof createImageBitmap !== "function") return file;
  let bitmap: ImageBitmap;
  try {
    bitmap = await createImageBitmap(file);
  } catch {
    return file;
  }
  const max = 1600;
  const scale = Math.min(1, max / Math.max(bitmap.width, bitmap.height));
  const width = Math.max(1, Math.round(bitmap.width * scale));
  const height = Math.max(1, Math.round(bitmap.height * scale));
  const canvas = document.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext("2d");
  if (!ctx) {
    bitmap.close();
    return file;
  }
  ctx.drawImage(bitmap, 0, 0, width, height);
  bitmap.close();
  const blob = await new Promise<Blob | null>((resolve) =>
    canvas.toBlob(resolve, "image/jpeg", 0.82),
  );
  if (!blob) return file;
  return new File([blob], `${file.name.replace(/\.[^.]+$/, "") || "document"}.jpg`, {
    type: "image/jpeg",
  });
}

export function parseStoragePathFromUrl(url?: string | null): string | null {
  if (!url) return null;
  if (url.startsWith("gs://")) {
    return url.replace(/^gs:\/\/[^/]+\//, "") || null;
  }
  try {
    const parsed = new URL(url);
    if (
      !parsed.hostname.includes("firebasestorage") &&
      !parsed.hostname.includes("googleapis.com")
    ) {
      return null;
    }
    const marker = "/o/";
    const idx = parsed.pathname.indexOf(marker);
    if (idx < 0) return null;
    return decodeURIComponent(parsed.pathname.slice(idx + marker.length));
  } catch {
    return null;
  }
}

function mimeFromPath(path: string, fallback = "application/octet-stream"): string {
  const lower = path.toLowerCase();
  if (lower.endsWith(".pdf")) return "application/pdf";
  if (lower.endsWith(".png")) return "image/png";
  if (lower.endsWith(".webp")) return "image/webp";
  if (lower.endsWith(".gif")) return "image/gif";
  if (lower.endsWith(".heic") || lower.endsWith(".heif")) return "image/heic";
  if (lower.endsWith(".jpg") || lower.endsWith(".jpeg")) return "image/jpeg";
  return fallback;
}

function mimeFromDataUrl(url: string): string {
  const match = /^data:([^;,]+)/i.exec(url);
  return match?.[1] || "application/octet-stream";
}

async function blobFromPath(path: string): Promise<KycDisplay> {
  const storage = getStorage(getFirebaseApp());
  const blob = await getBlob(ref(storage, path));
  const objectUrl = URL.createObjectURL(blob);
  return {
    url: objectUrl,
    mime: blob.type || mimeFromPath(path),
    revoke: () => URL.revokeObjectURL(objectUrl),
  };
}

export async function resolveKycDisplay(
  uid: string,
  kind: KycKind,
  storedUrl?: string,
  storedPath?: string,
): Promise<KycDisplay | null> {
  if (storedUrl?.startsWith("data:")) {
    return { url: storedUrl, mime: mimeFromDataUrl(storedUrl) };
  }

  const paths: string[] = [];
  const add = (path?: string | null) => {
    if (path && !paths.includes(path)) paths.push(path);
  };
  add(storedPath);
  add(parseStoragePathFromUrl(storedUrl));
  for (const ext of ["jpg", "jpeg", "png", "webp", "pdf", "heic", "heif", "gif"]) {
    add(`kyc/${uid}/${kind}.${ext}`);
  }

  for (const path of paths) {
    try {
      return await blobFromPath(path);
    } catch {
      // try the next candidate
    }
  }

  try {
    const storage = getStorage(getFirebaseApp());
    const listed = await listAll(ref(storage, `kyc/${uid}`));
    const match = listed.items.find((item) =>
      item.name.toLowerCase().startsWith(kind),
    );
    if (match) return await blobFromPath(match.fullPath);
  } catch {
    // folder may be empty or rules may block list
  }

  return null;
}

export async function uploadKycFile(
  uid: string,
  kind: KycKind,
  file: File,
): Promise<KycUpload> {
  if (!file.size) throw new Error("Choose a file to upload.");
  if (file.size > MAX_FILE_BYTES) {
    throw new Error("Each document must be 4 MB or smaller.");
  }

  const prepared = await prepareKycFile(file);
  if (prepared.size > MAX_FILE_BYTES) {
    throw new Error("Each document must be 4 MB or smaller.");
  }

  const path = `kyc/${uid}/${kind}.${safeExt(prepared)}`;
  try {
    const storage = getStorage(getFirebaseApp());
    const storageRef = ref(storage, path);
    await uploadBytes(storageRef, prepared, {
      contentType: prepared.type || "application/octet-stream",
    });
    const url = await getDownloadURL(storageRef);
    return { url, path };
  } catch (err) {
    console.warn("KYC storage upload failed:", err);
    throw new Error(
      "Document upload failed. Publish Storage rules for kyc/ in Firebase Console, then try a smaller photo or PDF.",
    );
  }
}
