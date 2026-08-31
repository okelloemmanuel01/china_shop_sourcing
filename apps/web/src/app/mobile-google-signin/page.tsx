"use client";

import { useEffect, useState } from "react";
import {
  getFirebaseAuth,
  getRedirectResult,
  GoogleAuthProvider,
  signInWithRedirect,
} from "@/lib/firebase";
import { PikUpLoading } from "@/components/PikUpLoading";

// Custom scheme registered in the Android app's manifest — must match exactly.
const APP_CALLBACK_URL = "com.campusshoppers.mobile://google-signin-callback";
const BRIDGE_FLAG = "css_google_bridge_v2";

function redirectToApp(params: Record<string, string>) {
  try {
    sessionStorage.removeItem(BRIDGE_FLAG);
  } catch {
    /* ignore */
  }
  window.location.replace(
    `${APP_CALLBACK_URL}?${new URLSearchParams(params).toString()}`,
  );
}

/**
 * Bridge page opened by the Android app in a Chrome Custom Tab.
 *
 * Uses Firebase Auth redirect (not a raw Google OAuth URL) so Google accepts
 * the pre-registered Firebase handler redirect URI and we avoid
 * redirect_uri_mismatch. After sign-in, the Google ID token is handed back
 * to the app via the custom URL scheme deep link.
 */
export default function MobileGoogleSignInPage() {
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let active = true;

    (async () => {
      try {
        const auth = getFirebaseAuth();
        const provider = new GoogleAuthProvider();
        provider.setCustomParameters({ prompt: "select_account" });

        const result = await getRedirectResult(auth);
        if (result?.user) {
          const idToken = await result.user.getIdToken();
          redirectToApp({ idToken });
          return;
        }

        const user = auth.currentUser;
        if (user) {
          const idToken = await user.getIdToken(true);
          redirectToApp({ idToken });
          return;
        }

        const started = sessionStorage.getItem(BRIDGE_FLAG);
        if (started === "1") {
          if (!active) return;
          const message =
            "Google sign-in did not finish. Close this tab and try again.";
          setError(message);
          redirectToApp({ error: message });
          return;
        }

        sessionStorage.setItem(BRIDGE_FLAG, "1");
        await signInWithRedirect(auth, provider);
      } catch (err) {
        if (!active) return;
        const message =
          err instanceof Error ? err.message : "Google sign-in failed";
        setError(message);
        redirectToApp({ error: message });
      }
    })();

    return () => {
      active = false;
    };
  }, []);

  if (error) {
    return (
      <div className="flex min-h-screen flex-col items-center justify-center gap-3 bg-neutral-50 p-6 text-center">
        <p className="font-display text-lg font-bold">Sign-in failed</p>
        <p className="text-sm text-neutral-600">{error}</p>
        <p className="text-xs text-neutral-400">Returning to the app…</p>
      </div>
    );
  }

  return <PikUpLoading label="Signing in with Google…" fullScreen />;
}
