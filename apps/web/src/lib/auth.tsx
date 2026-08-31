"use client";

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from "react";
import type { ApprovalStatus, PikUpUser, UserRole } from "@pikup/shared";
import {
  isAuthEntryPath,
  isBuyerAccountPath,
  normalizeAppPath,
} from "./buyerRoutes";
import { API_ROUTES, apiFetch } from "./api";
import {
  createUserWithEmailAndPassword,
  getFirebaseAuth,
  GoogleAuthProvider,
  isFirebaseConfigured,
  onAuthStateChanged,
  sendEmailVerification,
  signInWithEmailAndPassword,
  getRedirectResult,
  signInWithCredential,
  signInWithPopup,
  signInWithRedirect,
  signOut,
  type FirebaseUser,
} from "./firebase";
import { Capacitor } from "@capacitor/core";
import { Browser } from "@capacitor/browser";
import { App } from "@capacitor/app";
import {
  getFirestoreDoc,
  listCollectionDocs,
  setFirestoreDoc,
} from "./firestoreClient";
import { uploadKycFile } from "./storage";

export type SellerRegistration = {
  shopName: string;
  shopLocation: string;
  shopLatitude?: number;
  shopLongitude?: number;
  nationalIdFile: File;
  registrationCertFile: File;
};

type AuthContextValue = {
  firebaseUser: FirebaseUser | null;
  profile: PikUpUser | null;
  ready: boolean;
  profileReady: boolean;
  login: (email: string, password: string) => Promise<PikUpUser>;
  register: (
    name: string,
    email: string,
    password: string,
    role?: UserRole,
    seller?: SellerRegistration,
  ) => Promise<PikUpUser>;
  loginWithGoogle: () => Promise<PikUpUser>;
  logout: () => Promise<void>;
  refreshProfile: () => Promise<void>;
  resendVerificationEmail: () => Promise<void>;
  refreshEmailVerified: () => Promise<boolean>;
};

const AuthContext = createContext<AuthContextValue | null>(null);

const VALID_ROLES: UserRole[] = ["user", "seller", "admin"];

function asRole(value: unknown): UserRole | null {
  const role = String(value ?? "").trim().toLowerCase();
  return VALID_ROLES.includes(role as UserRole) ? (role as UserRole) : null;
}

function profileFromApi(me: {
  id: number;
  uid: string;
  name: string;
  email: string;
  phone?: string | null;
  role: UserRole;
}): PikUpUser {
  return {
    id: me.id,
    uid: me.uid,
    name: me.name,
    email: me.email,
    phone: me.phone ?? undefined,
    role: me.role,
  };
}

function localAdminEmails(): string[] {
  return (process.env.NEXT_PUBLIC_ADMIN_EMAILS || "")
    .split(",")
    .map((e) => e.trim().toLowerCase())
    .filter(Boolean);
}

function localSellerEmails(): string[] {
  return (process.env.NEXT_PUBLIC_SELLER_EMAILS || "")
    .split(",")
    .map((e) => e.trim().toLowerCase())
    .filter(Boolean);
}

export function roleFromEmail(email: string | null | undefined, fallback: UserRole = "user"): UserRole {
  const normalized = email?.trim().toLowerCase() ?? "";
  if (normalized && localAdminEmails().includes(normalized)) return "admin";
  if (normalized && localSellerEmails().includes(normalized)) return "seller";
  return fallback;
}

function withTimeout<T>(promise: Promise<T>, ms: number, label: string): Promise<T> {
  return new Promise((resolve, reject) => {
    const timer = window.setTimeout(() => reject(new Error(label)), ms);
    promise.then(
      (value) => {
        window.clearTimeout(timer);
        resolve(value);
      },
      (err) => {
        window.clearTimeout(timer);
        reject(err);
      },
    );
  });
}

function profileFromAuthUser(
  user: FirebaseUser,
  role?: UserRole,
): PikUpUser {
  const email = user.email ?? "";
  return {
    uid: user.uid,
    name: user.displayName ?? email.split("@")[0] ?? "User",
    email,
    role: role ?? roleFromEmail(email),
  };
}

function asApproval(value: unknown): ApprovalStatus | undefined {
  const status = String(value ?? "").trim().toLowerCase();
  if (status === "pending" || status === "approved" || status === "rejected") {
    return status;
  }
  return undefined;
}

function kycFromFirestore(data: Record<string, unknown>): Partial<PikUpUser> {
  const shopName = data.shop_name ?? data.shopName;
  const shopLocation = data.shop_location ?? data.shopLocation;
  const nationalIdUrl = data.national_id_url ?? data.nationalIdUrl;
  const registrationCertUrl =
    data.registration_cert_url ?? data.registrationCertUrl;
  const rejectionReason = data.rejection_reason ?? data.rejectionReason;
  return {
    shopName: shopName != null ? String(shopName) : undefined,
    shopLocation: shopLocation != null ? String(shopLocation) : undefined,
    nationalIdUrl: nationalIdUrl != null ? String(nationalIdUrl) : undefined,
    registrationCertUrl:
      registrationCertUrl != null ? String(registrationCertUrl) : undefined,
    rejectionReason:
      rejectionReason != null ? String(rejectionReason) : undefined,
  };
}

function mapFirestoreUser(
  uid: string,
  data: Record<string, unknown>,
  authUser: FirebaseUser,
): PikUpUser {
  const email = String(data.email ?? authUser.email ?? "");
  const firestoreRole = asRole(data.role);
  const hasSellerKyc = Boolean(
    data.shop_name ||
      data.shopName ||
      data.national_id_url ||
      data.nationalIdUrl ||
      data.shop_location ||
      data.shopLocation,
  );
  const role = roleFromEmail(
    email,
    firestoreRole ?? (hasSellerKyc ? "seller" : "user"),
  );
  const storedApproval = asApproval(data.approval_status ?? data.approvalStatus);
  return {
    id: data.id != null ? Number(data.id) || undefined : undefined,
    uid: String(data.uid ?? uid),
    name: String(data.name ?? authUser.displayName ?? email.split("@")[0] ?? "User"),
    email,
    phone: data.phone != null ? String(data.phone) : undefined,
    role: hasSellerKyc ? higherRole(role, "seller") : role,
    approvalStatus: storedApproval,
    ...kycFromFirestore(data),
  };
}

function higherRole(a: UserRole, b: UserRole): UserRole {
  const rank = { user: 0, seller: 1, admin: 2 };
  return rank[a] >= rank[b] ? a : b;
}

function firestoreUserDocIdFromEmail(email: string): string {
  return email.trim().toLowerCase().replace(/[^a-zA-Z0-9]/g, "_");
}

async function loadProfileFromFirestore(
  user: FirebaseUser,
): Promise<PikUpUser | null> {
  try {
    const application = await getFirestoreDoc("seller_applications", user.uid);
    const byUid = await getFirestoreDoc("users", user.uid);
    const email = user.email?.trim().toLowerCase();
    const bySanitized = email
      ? await getFirestoreDoc("users", firestoreUserDocIdFromEmail(email))
      : null;
    const byEmail = email ? await getFirestoreDoc("users", email) : null;
    const userDoc = byUid ?? bySanitized ?? byEmail;
    if (!userDoc && !application) return null;
    const merged = {
      ...(userDoc ?? {}),
      ...(application ?? {}),
      role: String(
        application?.role ?? userDoc?.role ?? (application ? "seller" : "user"),
      ),
    };
    return mapFirestoreUser(user.uid, merged, user);
  } catch (err) {
    console.warn("Firestore profile lookup failed:", err);
    return null;
  }
}

async function detectSellerFromShops(
  user: FirebaseUser,
): Promise<{ sellerId?: number } | null> {
  try {
    const rows = await listCollectionDocs("shops");
    const email = user.email?.trim().toLowerCase() ?? "";
    const uid = user.uid;
    for (const { data } of rows) {
      const shopEmail = String(data.email ?? "").trim().toLowerCase();
      const sellerUid = String(
        data.seller_uid ??
          data.firebase_uid ??
          data.uid ??
          data.owner_uid ??
          "",
      );
      const sellerId = Number(data.seller_id ?? data.sellerId ?? 0) || undefined;
      if (email && shopEmail && shopEmail === email) {
        return { sellerId };
      }
      if (sellerUid && sellerUid === uid) {
        return { sellerId };
      }
    }
    return null;
  } catch (err) {
    console.warn("Shop owner lookup failed:", err);
    return null;
  }
}

async function upsertFirestoreUserProfile(input: {
  uid: string;
  name: string;
  email: string;
  role: UserRole;
  phone?: string;
  id?: number;
  approvalStatus?: ApprovalStatus;
  shopName?: string;
  shopLocation?: string;
  shopLatitude?: number;
  shopLongitude?: number;
  nationalIdUrl?: string;
  nationalIdPath?: string;
  registrationCertUrl?: string;
  registrationCertPath?: string;
  acceptedSellerTerms?: boolean;
  rejectionReason?: string | null;
}) {
  const now = new Date().toISOString();
  const payload: Record<string, unknown> = {
    uid: input.uid,
    name: input.name,
    email: input.email,
    role: input.role,
    phone: input.phone ?? null,
    ...(input.id != null ? { id: input.id } : {}),
    updated_at: now,
    created_at: now,
  };
  if (input.approvalStatus) payload.approval_status = input.approvalStatus;
  if (input.shopName != null) payload.shop_name = input.shopName;
  if (input.shopLocation != null) payload.shop_location = input.shopLocation;
  if (input.shopLatitude != null) payload.shop_latitude = input.shopLatitude;
  if (input.shopLongitude != null) payload.shop_longitude = input.shopLongitude;
  if (input.nationalIdUrl != null) payload.national_id_url = input.nationalIdUrl;
  if (input.nationalIdPath != null) payload.national_id_path = input.nationalIdPath;
  if (input.registrationCertUrl != null) {
    payload.registration_cert_url = input.registrationCertUrl;
  }
  if (input.registrationCertPath != null) {
    payload.registration_cert_path = input.registrationCertPath;
  }
  if (input.acceptedSellerTerms != null) {
    payload.accepted_seller_terms = input.acceptedSellerTerms;
    payload.commission_rate = 10;
  }
  if (input.rejectionReason !== undefined) {
    payload.rejection_reason = input.rejectionReason;
  }
  await setFirestoreDoc("users", input.uid, payload);
  if (input.approvalStatus || input.nationalIdUrl || input.shopName) {
    await setFirestoreDoc("seller_applications", input.uid, payload);
  }
}

function friendlyFirebaseError(err: unknown): string {
  const message = err instanceof Error ? err.message : String(err);
  if (/auth\/popup-closed-by-user/i.test(message)) {
    return "Google sign-in was cancelled.";
  }
  if (/auth\/invalid-action/i.test(message)) {
    return "Google sign-in could not start on this page. Try again, or use email sign-in.";
  }
  if (/auth\/operation-not-allowed/i.test(message)) {
    return "Google sign-in is not enabled for this site yet.";
  }
  if (/auth\/popup-blocked/i.test(message)) {
    return "Opening Google sign-in in your browser… If nothing happens, try again.";
  }
  if (/auth\/unauthorized-domain/i.test(message)) {
    return "This domain is not authorized. Add it in Firebase Auth → Settings → Authorized domains.";
  }
  if (/Sign in to continue|fetch failed|Failed to fetch/i.test(message)) {
    return "Could not reach the China Shop Sourcing API. Try again in a moment.";
  }
  if (/DEVELOPER_ERROR|ApiException:\s*10|sign_in_failed|10:/i.test(message)) {
    return "Google sign-in is not configured for this APK. Add your app SHA-1 fingerprint in Firebase Console → Project settings → Android app, then rebuild.";
  }
  return message;
}

function shouldOpenGoogleInBrowser(): boolean {
  if (typeof window === "undefined") return false;
  if (Capacitor.isNativePlatform()) return true;
  const platform = Capacitor.getPlatform();
  return platform === "android" || platform === "ios";
}

function isMobileWeb(): boolean {
  if (typeof window === "undefined") return false;
  return /Android|iPhone|iPad|iPod/i.test(navigator.userAgent);
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const [firebaseUser, setFirebaseUser] = useState<FirebaseUser | null>(null);
  const [profile, setProfile] = useState<PikUpUser | null>(null);
  const [ready, setReady] = useState(false);
  const [profileReady, setProfileReady] = useState(false);
  const loadSeq = useRef(0);
  const profileRef = useRef<PikUpUser | null>(null);
  const suppressAuthLoad = useRef(false);
  profileRef.current = profile;

  const loadProfile = useCallback(async (user: FirebaseUser) => {
    const gen = ++loadSeq.current;
    setProfileReady(false);
    let bootTimer = 0;

    const finish = (next: PikUpUser, previousRole?: UserRole) => {
      if (bootTimer) {
        window.clearTimeout(bootTimer);
        bootTimer = 0;
      }
      const existing = profileRef.current;
      const resolved = {
        ...existing,
        ...next,
        shopName: next.shopName ?? existing?.shopName,
        shopLocation: next.shopLocation ?? existing?.shopLocation,
        nationalIdUrl: next.nationalIdUrl ?? existing?.nationalIdUrl,
        registrationCertUrl:
          next.registrationCertUrl ?? existing?.registrationCertUrl,
        approvalStatus: next.approvalStatus ?? existing?.approvalStatus,
        role: higherRole(
          roleFromEmail(next.email, next.role),
          existing?.role ?? "user",
        ),
      };
      if (
        resolved.role === "seller" &&
        resolved.approvalStatus !== "approved" &&
        resolved.approvalStatus !== "rejected"
      ) {
        resolved.approvalStatus = resolved.approvalStatus ?? "pending";
      }
      if (gen === loadSeq.current) {
        setProfile(resolved);
        setProfileReady(true);
      }
      const prev = previousRole ?? "user";
      if (
        (resolved.role === "seller" || resolved.role === "admin") &&
        higherRole(resolved.role, prev) === resolved.role
      ) {
        void apiFetch(API_ROUTES.usersMe, {
          method: "PATCH",
          body: JSON.stringify({ role: resolved.role, name: resolved.name }),
        }).catch((err) => {
          console.warn("Could not sync account role to API:", err);
        });
        void upsertFirestoreUserProfile({
          uid: user.uid,
          name: resolved.name,
          email: resolved.email,
          role: resolved.role,
          id: resolved.id,
          phone: resolved.phone,
          approvalStatus: resolved.approvalStatus,
          shopName: resolved.shopName,
          shopLocation: resolved.shopLocation,
        }).catch(() => {});
      }
      return resolved;
    };

    const enrich = async (base: PikUpUser) => {
      const fs = await loadProfileFromFirestore(user);
      const shop =
        base.role === "user" ? await detectSellerFromShops(user) : null;
      let role: UserRole = base.role;
      let id = base.id;
      let name = base.name;
      let approvalStatus = fs?.approvalStatus ?? base.approvalStatus;
      if (fs) {
        role = higherRole(role, fs.role);
        // Keep the API user id for order matching. Firestore/mobile ids often differ.
        id = id ?? fs.id;
        if (fs.name) name = fs.name;
        approvalStatus = fs.approvalStatus ?? approvalStatus;
      }
      if (
        base.role === "user" &&
        shop &&
        approvalStatus !== "pending" &&
        approvalStatus !== "rejected"
      ) {
        role = higherRole(role, "seller");
        id = id ?? shop.sellerId;
        if (role === "seller" && !approvalStatus) approvalStatus = "approved";
      }
      if (base.role === "seller" && approvalStatus !== "rejected") {
        approvalStatus = "approved";
        role = "seller";
      }
      return finish(
        {
          ...base,
          ...(fs
            ? {
                shopName: fs.shopName,
                shopLocation: fs.shopLocation,
                nationalIdUrl: fs.nationalIdUrl,
                registrationCertUrl: fs.registrationCertUrl,
                rejectionReason: fs.rejectionReason,
              }
            : {}),
          name,
          id,
          phone: base.phone ?? fs?.phone,
          role,
          approvalStatus,
        },
        base.role,
      );
    };

    bootTimer = window.setTimeout(() => {
      if (gen !== loadSeq.current) return;
      // Previously this guessed role: "user" via profileFromAuthUser() when
      // the real API/Firestore lookup was just slow (not actually a plain
      // user) — that guess then tripped role-based route guards, bouncing
      // sellers to the customer home mid-resolution. Never fabricate a role;
      // just stop blocking on it and let the real lookup finish() whenever
      // it actually completes. AuthGuard has its own longer "truly stuck"
      // fallback for the case where it never does.
      setProfileReady(true);
    }, 4000);

    try {
      await withTimeout(user.getIdToken(true), 8000, "token-timeout");
      // Ensure the API account exists before reading profile (important on APK).
      await withTimeout(
        apiFetch(API_ROUTES.usersMe, {
          method: "PATCH",
          body: JSON.stringify({
            name: user.displayName ?? user.email?.split("@")[0] ?? "User",
          }),
        }),
        5000,
        "profile-sync-timeout",
      ).catch(() => {});
      const me = await withTimeout(
        apiFetch<{
          id: number;
          uid: string;
          name: string;
          email: string;
          phone?: string | null;
          role: UserRole;
        }>(API_ROUTES.usersMe),
        8000,
        "profile-timeout",
      );
      return enrich(profileFromApi(me));
    } catch (err) {
      console.warn(
        "China Shop Sourcing API profile unavailable — loading role from Firestore.",
        err,
      );
      try {
        return await enrich(profileFromAuthUser(user));
      } catch (fallbackErr) {
        const fallback = profileFromAuthUser(user);
        finish(fallback);
        console.warn("Profile fallback failed:", fallbackErr);
        return fallback;
      }
    }
  }, []);

  useEffect(() => {
    let unsub = () => {};
    try {
      if (!isFirebaseConfigured()) {
        setReady(true);
        setProfileReady(true);
        return;
      }
      const auth = getFirebaseAuth();
      void getRedirectResult(auth)
        .then((cred) => {
          if (cred?.user) void loadProfile(cred.user);
        })
        .catch((err) => {
          console.warn("Google redirect sign-in:", err);
        });
      unsub = onAuthStateChanged(auth, (user) => {
        setFirebaseUser(user);
        setReady(true);
        if (user) {
          if (suppressAuthLoad.current) return;
          setProfileReady(false);
          void loadProfile(user);
        } else {
          loadSeq.current += 1;
          setProfile(null);
          setProfileReady(true);
        }
      });
    } catch (err) {
      console.error("Firebase auth failed to start:", err);
      setReady(true);
      setProfileReady(true);
    }
    const bootTimeout = window.setTimeout(() => {
      setReady(true);
    }, 2500);
    return () => {
      unsub();
      window.clearTimeout(bootTimeout);
    };
  }, [loadProfile]);

  const login = useCallback(async (email: string, password: string) => {
    try {
      const cred = await signInWithEmailAndPassword(
        getFirebaseAuth(),
        email,
        password,
      );
      return loadProfile(cred.user);
    } catch (err) {
      throw new Error(friendlyFirebaseError(err));
    }
  }, [loadProfile]);

  const register = useCallback(
    async (
      name: string,
      email: string,
      password: string,
      role: UserRole = "user",
      seller?: SellerRegistration,
    ) => {
      if (role === "admin") {
        throw new Error("Admin accounts cannot be created from this form.");
      }
      if (role === "seller") {
        if (!seller?.shopName.trim()) {
          throw new Error("Shop name is required for seller registration.");
        }
        if (!seller.shopLocation.trim()) {
          throw new Error("Shop location is required for seller registration.");
        }
        if (!seller.nationalIdFile) {
          throw new Error("Upload a photo of your national ID.");
        }
        if (!seller.registrationCertFile) {
          throw new Error("Upload your business registration certificate.");
        }
      }
      try {
        suppressAuthLoad.current = true;
        loadSeq.current += 1;
        const cred = await createUserWithEmailAndPassword(
          getFirebaseAuth(),
          email,
          password,
        );
        const uid = cred.user.uid;
        setFirebaseUser(cred.user);
        void sendEmailVerification(cred.user).catch((err) => {
          console.warn("Could not send verification email:", err);
        });
        const approvalStatus: ApprovalStatus | undefined =
          role === "seller" ? "pending" : undefined;
        let nationalIdUrl: string | undefined;
        let nationalIdPath: string | undefined;
        let registrationCertUrl: string | undefined;
        let registrationCertPath: string | undefined;
        if (role === "seller" && seller) {
          const idDoc = await uploadKycFile(
            uid,
            "national-id",
            seller.nationalIdFile,
          );
          const certDoc = await uploadKycFile(
            uid,
            "registration-cert",
            seller.registrationCertFile,
          );
          nationalIdUrl = idDoc.url;
          nationalIdPath = idDoc.path;
          registrationCertUrl = certDoc.url;
          registrationCertPath = certDoc.path;
        }
        try {
          await upsertFirestoreUserProfile({
            uid,
            name,
            email,
            role,
            approvalStatus,
            shopName: seller?.shopName.trim(),
            shopLocation: seller?.shopLocation.trim(),
            shopLatitude: seller?.shopLatitude,
            shopLongitude: seller?.shopLongitude,
            nationalIdUrl,
            nationalIdPath,
            registrationCertUrl,
            registrationCertPath,
            acceptedSellerTerms: role === "seller",
          });
        } catch (err) {
          console.warn("Firestore user profile write failed:", err);
          if (role === "seller") {
            throw new Error(
              "Your account was created but we could not save your seller documents. Try again or contact support.",
            );
          }
        }
        try {
          await apiFetch(API_ROUTES.usersMe, {
            method: "PATCH",
            body: JSON.stringify({ name, role }),
          });
        } catch {
          // API optional while Postgres is down.
        }
        const registered: PikUpUser = {
          uid,
          name,
          email,
          role: roleFromEmail(email, role),
          approvalStatus,
          shopName: seller?.shopName.trim(),
          shopLocation: seller?.shopLocation.trim(),
          nationalIdUrl,
          registrationCertUrl,
        };
        setProfile(registered);
        setProfileReady(true);
        setReady(true);
        suppressAuthLoad.current = false;
        const refreshed = await loadProfile(cred.user);
        return refreshed.role === "seller" || registered.role === "seller"
          ? { ...registered, ...refreshed, role: "seller" as const, approvalStatus: refreshed.approvalStatus ?? registered.approvalStatus }
          : refreshed;
      } catch (err) {
        suppressAuthLoad.current = false;
        throw new Error(friendlyFirebaseError(err));
      }
    },
    [loadProfile],
  );

  const loginWithGoogle = useCallback(async () => {
    const auth = getFirebaseAuth();
    // Firebase's web signInWithPopup/signInWithRedirect rely on
    // sessionStorage surviving a full-page round trip to accounts.google.com,
    // which Capacitor's embedded WebView doesn't preserve — it fails with
    // "missing initial state". Google's native Android Sign-In SDK avoids that,
    // but ties correctness to Play Services + OAuth-client SHA-1 registration,
    // which turned out to be fragile (a SHA-1/package collision with an
    // unrelated project broke it outright). Instead, open Google sign-in in a
    // real Chrome Custom Tab (a genuine browser, so the exact signInWithPopup
    // flow that already works on desktop web works here too) and hand the
    // resulting credential back to the app via a custom URL scheme deep link.
    if (shouldOpenGoogleInBrowser()) {
      return new Promise<PikUpUser>((resolve, reject) => {
        let settled = false;
        let listenerHandle: { remove: () => Promise<void> } | null = null;

        const finish = (fn: () => void) => {
          if (settled) return;
          settled = true;
          void listenerHandle?.remove();
          void Browser.close().catch(() => {});
          fn();
        };

        App.addListener("appUrlOpen", ({ url }) => {
          if (!url.startsWith("com.campusshoppers.mobile://google-signin-callback")) {
            return;
          }
          const params = new URL(url).searchParams;
          const errorParam = params.get("error");
          if (errorParam) {
            finish(() => reject(new Error(errorParam)));
            return;
          }
          const idToken = params.get("idToken");
          if (!idToken) {
            finish(() =>
              reject(new Error("Google sign-in did not return a token.")),
            );
            return;
          }
          const accessToken = params.get("accessToken") ?? undefined;
          void (async () => {
            try {
              const credential = GoogleAuthProvider.credential(
                idToken,
                accessToken,
              );
              const cred = await signInWithCredential(auth, credential);
              const profile = await loadProfile(cred.user);
              finish(() => resolve(profile));
            } catch (err) {
              finish(() => reject(new Error(friendlyFirebaseError(err))));
            }
          })();
        }).then((handle) => {
          listenerHandle = handle;
        });

        Browser.open({
          url: "https://chinashopsourcing.shop/mobile-google-signin/",
        }).catch((err) => {
          finish(() => reject(new Error(friendlyFirebaseError(err))));
        });
      });
    }
    const provider = new GoogleAuthProvider();
    provider.setCustomParameters({ prompt: "select_account" });
    try {
      if (isMobileWeb()) {
        await signInWithRedirect(auth, provider);
        throw new Error("Redirecting to Google…");
      }
      const cred = await signInWithPopup(auth, provider);
      return loadProfile(cred.user);
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      if (
        /auth\/popup-blocked|auth\/cancelled-popup-request|popup-closed|Cross-Origin-Opener-Policy/i.test(
          message,
        )
      ) {
        await signInWithRedirect(auth, provider);
        throw new Error("Redirecting to Google…");
      }
      throw new Error(friendlyFirebaseError(err));
    }
  }, [loadProfile]);

  const logout = useCallback(async () => {
    await signOut(getFirebaseAuth());
    loadSeq.current += 1;
    setProfile(null);
    setProfileReady(true);
  }, []);

  const refreshProfile = useCallback(async () => {
    const user = getFirebaseAuth().currentUser;
    if (user) await loadProfile(user);
  }, [loadProfile]);

  const resendVerificationEmail = useCallback(async () => {
    const user = getFirebaseAuth().currentUser;
    if (!user) throw new Error("Sign in first.");
    try {
      await sendEmailVerification(user);
    } catch (err) {
      throw new Error(friendlyFirebaseError(err));
    }
  }, []);

  /** Re-checks Firebase's own record of whether the email was verified. */
  const refreshEmailVerified = useCallback(async () => {
    const user = getFirebaseAuth().currentUser;
    if (!user) return false;
    await user.reload();
    setFirebaseUser(getFirebaseAuth().currentUser);
    return getFirebaseAuth().currentUser?.emailVerified ?? false;
  }, []);

  const value = useMemo(
    () => ({
      firebaseUser,
      profile,
      ready,
      profileReady,
      login,
      register,
      loginWithGoogle,
      logout,
      refreshProfile,
      resendVerificationEmail,
      refreshEmailVerified,
    }),
    [
      firebaseUser,
      profile,
      ready,
      profileReady,
      login,
      register,
      loginWithGoogle,
      logout,
      refreshProfile,
      resendVerificationEmail,
      refreshEmailVerified,
    ],
  );

  return (
    <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
  );
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth must be used within AuthProvider");
  return ctx;
}

export function roleHomePath(role?: UserRole): string {
  switch (role) {
    case "seller":
      return "/seller/";
    case "admin":
      return "/admin/";
    default:
      return "/home/";
  }
}

export function isSellerAwaitingApproval(
  profile?: Pick<PikUpUser, "role" | "approvalStatus" | "shopName"> | null,
): boolean {
  if (!profile) return false;
  if (profile.approvalStatus === "approved") return false;
  if (profile.approvalStatus === "rejected") return false;
  if (profile.approvalStatus === "pending") return true;
  // Sellers already approved in the API (no KYC flag) should reach the seller dashboard.
  if (profile.role === "seller") return false;
  // Buyer who submitted seller registration but is not approved yet.
  return Boolean(profile.shopName);
}

export function accountHomePath(
  profile?: Pick<PikUpUser, "role" | "approvalStatus" | "shopName"> | null,
): string {
  if (!profile) return "/home/";
  if (isSellerAwaitingApproval(profile)) return "/pending/";
  return roleHomePath(profile.role);
}

export function destinationAfterSignIn(
  profile: Pick<PikUpUser, "role" | "approvalStatus" | "shopName">,
  nextPath?: string | null,
): string {
  const home = accountHomePath(profile);
  if (nextPath && !isAuthEntryPath(nextPath)) {
    if (isBuyerAccountPath(nextPath)) {
      return normalizeAppPath(nextPath);
    }
    if (profile.role === "user" && !profile.shopName) {
      return normalizeAppPath(nextPath);
    }
  }
  return home;
}
