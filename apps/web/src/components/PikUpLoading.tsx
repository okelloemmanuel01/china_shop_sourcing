"use client";

type Props = {
  label?: string;
  fullScreen?: boolean;
};

/** Lightweight loading state — a spinner and a moving bar, no logo image. */
export function PikUpLoading({
  label = "Loading…",
  fullScreen = false,
}: Props) {
  return (
    <div
      className={`flex flex-col items-center justify-center gap-4 ${
        fullScreen ? "min-h-screen bg-neutral-50" : "min-h-[40vh]"
      }`}
      role="status"
      aria-live="polite"
      aria-label={label}
    >
      <div className="shoppia-loader relative flex h-10 w-10 items-center justify-center">
        <span className="shoppia-loader-ring absolute inset-0 rounded-full" />
      </div>
      <p className="text-xs text-neutral-500">{label}</p>
      <div className="shoppia-boot-bar shoppia-boot-bar-light" aria-hidden>
        <span />
      </div>
    </div>
  );
}
