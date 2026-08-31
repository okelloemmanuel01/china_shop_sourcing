"use client";

import Link from "next/link";
import { useAuth } from "@/lib/auth";
import { useSignInPrompt } from "@/lib/signInPrompt";

/** Navigate when signed in; otherwise open the sign-in overlay. */
export function AuthLink({
  href,
  className,
  children,
}: {
  href: string;
  className?: string;
  children: React.ReactNode;
}) {
  const { firebaseUser } = useAuth();
  const { openSignIn } = useSignInPrompt();

  if (firebaseUser) {
    return (
      <Link href={href} className={className}>
        {children}
      </Link>
    );
  }

  return (
    <button
      type="button"
      className={`appearance-none border-0 bg-transparent p-0 text-left text-inherit ${className ?? ""}`}
      onClick={() => openSignIn(href)}
    >
      {children}
    </button>
  );
}
