import Link from "next/link";

export default function NotFound() {
  return (
    <div className="flex min-h-screen flex-col items-center justify-center bg-accent px-6 text-center text-white">
      <img src="/logo-192.png" alt="" className="mb-4 h-20 w-20 rounded-full bg-white object-contain" />
      <p className="font-display text-3xl font-bold tracking-tight">China Shop</p>
      <p className="mt-1 text-sm font-bold uppercase tracking-[0.28em] text-black">Sourcing</p>
      <h1 className="mt-6 text-lg font-semibold">Page not found</h1>
      <p className="mt-2 max-w-sm text-sm text-white/60">
        That link does not exist. Head back to the shop and keep browsing.
      </p>
      <Link
        href="/home/"
        className="mt-8 rounded-lg bg-white px-4 py-2 text-sm font-semibold text-accent"
      >
        Go to shop
      </Link>
    </div>
  );
}
