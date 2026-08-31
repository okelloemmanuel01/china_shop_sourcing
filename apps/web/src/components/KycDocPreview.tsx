"use client";

import { useEffect, useState } from "react";
import {
  resolveKycDisplay,
  type KycKind,
} from "@/lib/storage";

function isPdf(mime: string, url: string): boolean {
  return (
    mime.includes("pdf") ||
    /\.pdf(\?|$)/i.test(url) ||
    url.startsWith("data:application/pdf")
  );
}

function isImage(mime: string, url: string): boolean {
  return mime.startsWith("image/") || url.startsWith("data:image/");
}

export function KycDocPreview({
  label,
  uid,
  kind,
  url,
  path,
}: {
  label: string;
  uid: string;
  kind: KycKind;
  url?: string;
  path?: string;
}) {
  const [src, setSrc] = useState<string | null>(null);
  const [mime, setMime] = useState("");
  const [status, setStatus] = useState<"loading" | "ready" | "missing" | "error">(
    "loading",
  );
  const [open, setOpen] = useState(false);

  useEffect(() => {
    let revoke: (() => void) | undefined;
    let cancelled = false;
    setStatus("loading");
    setSrc(null);
    void resolveKycDisplay(uid, kind, url, path)
      .then((resolved) => {
        if (cancelled) {
          resolved?.revoke?.();
          return;
        }
        if (!resolved) {
          setStatus("missing");
          return;
        }
        revoke = resolved.revoke;
        setSrc(resolved.url);
        setMime(resolved.mime);
        setStatus("ready");
      })
      .catch(() => {
        if (!cancelled) setStatus("error");
      });
    return () => {
      cancelled = true;
      revoke?.();
    };
  }, [uid, kind, url, path]);

  if (status === "loading") {
    return (
      <div className="rounded-lg border border-neutral-200 bg-neutral-50 p-3">
        <p className="text-xs font-medium text-neutral-600">{label}</p>
        <p className="mt-2 text-xs text-neutral-500">Loading document…</p>
      </div>
    );
  }

  if (status !== "ready" || !src) {
    return (
      <p className="text-xs text-neutral-500">
        {label}: {status === "error" ? "could not open" : "not uploaded"}
      </p>
    );
  }

  const pdf = isPdf(mime, src);
  const image = !pdf && isImage(mime, src);

  return (
    <div>
      <p className="mb-1 text-xs font-medium text-neutral-600">{label}</p>
      {image ? (
        <button
          type="button"
          className="block w-full overflow-hidden rounded-lg border bg-neutral-50"
          onClick={() => setOpen(true)}
        >
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src={src}
            alt={label}
            className="h-44 w-full object-contain"
          />
        </button>
      ) : (
        <iframe
          title={label}
          src={src}
          className="h-44 w-full rounded-lg border bg-white"
        />
      )}
      <div className="mt-2 flex flex-wrap gap-3">
        {image && (
          <button
            type="button"
            className="text-xs font-semibold text-accent underline"
            onClick={() => setOpen(true)}
          >
            View larger
          </button>
        )}
        <a
          href={src}
          target="_blank"
          rel="noreferrer"
          className="text-xs font-semibold text-accent underline"
        >
          Open in new tab
        </a>
        <a
          href={src}
          download={`${kind}`}
          className="text-xs font-semibold text-accent underline"
        >
          Download
        </a>
      </div>
      {open && image && (
        <div
          className="fixed inset-0 z-[80] flex items-center justify-center bg-black/80 p-4"
          onClick={() => setOpen(false)}
        >
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src={src}
            alt={label}
            className="max-h-full max-w-full rounded object-contain"
            onClick={(e) => e.stopPropagation()}
          />
        </div>
      )}
    </div>
  );
}
