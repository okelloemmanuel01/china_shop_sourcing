"use client";

/** Browser Cloudinary upload (same cloud as mobile; static web has no upload proxy). */
const cloudName =
  process.env.NEXT_PUBLIC_CLOUDINARY_CLOUD_NAME?.trim() || "dgy7osu7d";
const apiKey =
  process.env.NEXT_PUBLIC_CLOUDINARY_API_KEY?.trim() || "777728745364643";
const apiSecret =
  process.env.NEXT_PUBLIC_CLOUDINARY_API_SECRET?.trim() ||
  "wlcusyT9C7nAkjlA_SLT8tMzqhU";

async function sha1Hex(message: string): Promise<string> {
  const data = new TextEncoder().encode(message);
  const hash = await crypto.subtle.digest("SHA-1", data);
  return Array.from(new Uint8Array(hash))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export async function uploadProductImage(
  file: File,
  shopId: number,
): Promise<string> {
  if (!cloudName || !apiKey || !apiSecret) {
    throw new Error("Cloudinary is not configured for image uploads.");
  }

  const folder = `pikup/products/${shopId}`;
  const timestamp = Math.floor(Date.now() / 1000).toString();
  const toSign = `folder=${folder}&timestamp=${timestamp}${apiSecret}`;
  const signature = await sha1Hex(toSign);

  const body = new FormData();
  body.append("file", file);
  body.append("api_key", apiKey);
  body.append("timestamp", timestamp);
  body.append("signature", signature);
  body.append("folder", folder);

  const res = await fetch(
    `https://api.cloudinary.com/v1_1/${cloudName}/image/upload`,
    { method: "POST", body },
  );
  const json = (await res.json()) as {
    secure_url?: string;
    url?: string;
    error?: { message?: string };
  };
  if (!res.ok) {
    throw new Error(
      json.error?.message || `Image upload failed (${res.status})`,
    );
  }
  const url = json.secure_url || json.url;
  if (!url) throw new Error("Cloudinary response missing image URL");
  return url;
}
