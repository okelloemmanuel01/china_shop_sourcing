"use client";

import { initializeApp, getApps, getApp, type FirebaseApp } from "firebase/app";
import * as firebaseAuth from "firebase/auth";
import type { Auth, User as FirebaseUser } from "firebase/auth";

const firebaseConfig = {
  apiKey: process.env.NEXT_PUBLIC_FIREBASE_API_KEY ?? "",
  authDomain:
    process.env.NEXT_PUBLIC_FIREBASE_AUTH_DOMAIN ??
    "campus-shoppers.firebaseapp.com",
  projectId: process.env.NEXT_PUBLIC_FIREBASE_PROJECT_ID ?? "campus-shoppers",
  storageBucket:
    process.env.NEXT_PUBLIC_FIREBASE_STORAGE_BUCKET ??
    "campus-shoppers.firebasestorage.app",
  messagingSenderId:
    process.env.NEXT_PUBLIC_FIREBASE_MESSAGING_SENDER_ID ?? "591332015031",
  appId: process.env.NEXT_PUBLIC_FIREBASE_APP_ID ?? "",
};

export function isFirebaseConfigured(): boolean {
  return Boolean(firebaseConfig.apiKey && firebaseConfig.appId);
}

function resolveExport(mod: object, key: string): unknown {
  const rec = mod as Record<string, unknown> & {
    default?: Record<string, unknown> & { default?: Record<string, unknown> };
  };
  const bags = [rec, rec.default, rec.default?.default];
  for (const bag of bags) {
    if (bag && typeof bag === "object" && bag[key] != null) {
      return bag[key];
    }
  }
  return undefined;
}

function named<T>(mod: object, key: string): T {
  const value = resolveExport(mod, key);
  if (value != null) return value as T;
  return ((..._args: unknown[]) => {
    throw new Error(
      `Firebase SDK is missing "${key}". Stop the Next.js server, delete apps/web/.next, then run npm run dev again.`,
    );
  }) as T;
}

export const getAuth = named<typeof firebaseAuth.getAuth>(
  firebaseAuth,
  "getAuth",
);
export const onAuthStateChanged = named<typeof firebaseAuth.onAuthStateChanged>(
  firebaseAuth,
  "onAuthStateChanged",
);
export const signInWithEmailAndPassword = named<
  typeof firebaseAuth.signInWithEmailAndPassword
>(firebaseAuth, "signInWithEmailAndPassword");
export const createUserWithEmailAndPassword = named<
  typeof firebaseAuth.createUserWithEmailAndPassword
>(firebaseAuth, "createUserWithEmailAndPassword");
export const signInWithPopup = named<typeof firebaseAuth.signInWithPopup>(
  firebaseAuth,
  "signInWithPopup",
);
export const signInWithRedirect = named<typeof firebaseAuth.signInWithRedirect>(
  firebaseAuth,
  "signInWithRedirect",
);
export const getRedirectResult = named<typeof firebaseAuth.getRedirectResult>(
  firebaseAuth,
  "getRedirectResult",
);
export const GoogleAuthProvider = named<typeof firebaseAuth.GoogleAuthProvider>(
  firebaseAuth,
  "GoogleAuthProvider",
);
export const signOut = named<typeof firebaseAuth.signOut>(
  firebaseAuth,
  "signOut",
);
export const signInWithCredential = named<
  typeof firebaseAuth.signInWithCredential
>(firebaseAuth, "signInWithCredential");
export const sendPasswordResetEmail = named<
  typeof firebaseAuth.sendPasswordResetEmail
>(firebaseAuth, "sendPasswordResetEmail");
export const sendEmailVerification = named<
  typeof firebaseAuth.sendEmailVerification
>(firebaseAuth, "sendEmailVerification");

export type { Auth, FirebaseUser };

let app: FirebaseApp | null = null;
let auth: Auth | null = null;

export function getFirebaseApp(): FirebaseApp {
  if (typeof window === "undefined") {
    throw new Error("Firebase can only be used in the browser");
  }
  if (!isFirebaseConfigured()) {
    throw new Error(
      "Firebase is not configured. Set NEXT_PUBLIC_FIREBASE_API_KEY and NEXT_PUBLIC_FIREBASE_APP_ID before building.",
    );
  }
  if (!app) {
    app = getApps().length ? getApp() : initializeApp(firebaseConfig);
  }
  return app;
}

export function getFirebaseAuth(): Auth {
  if (!auth) {
    auth = getAuth(getFirebaseApp());
  }
  return auth;
}
