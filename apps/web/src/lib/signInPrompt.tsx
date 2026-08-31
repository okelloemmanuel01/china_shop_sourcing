"use client";

import {
  createContext,
  useCallback,
  useContext,
  useMemo,
  useState,
  type ReactNode,
} from "react";
import { SignInModal } from "@/components/SignInModal";

type SignInPromptValue = {
  open: boolean;
  nextPath: string | null;
  openSignIn: (nextPath?: string) => void;
  closeSignIn: () => void;
};

const SignInPromptContext = createContext<SignInPromptValue | null>(null);

export function SignInPromptProvider({ children }: { children: ReactNode }) {
  const [open, setOpen] = useState(false);
  const [nextPath, setNextPath] = useState<string | null>(null);

  const openSignIn = useCallback((next?: string) => {
    setNextPath(next ?? null);
    setOpen(true);
  }, []);

  const closeSignIn = useCallback(() => {
    setOpen(false);
    setNextPath(null);
  }, []);

  const value = useMemo(
    () => ({ open, nextPath, openSignIn, closeSignIn }),
    [open, nextPath, openSignIn, closeSignIn],
  );

  return (
    <SignInPromptContext.Provider value={value}>
      {children}
      <SignInModal open={open} nextPath={nextPath} onClose={closeSignIn} />
    </SignInPromptContext.Provider>
  );
}

export function useSignInPrompt() {
  const ctx = useContext(SignInPromptContext);
  if (!ctx) {
    throw new Error("useSignInPrompt must be used within SignInPromptProvider");
  }
  return ctx;
}
