"use client";

import { usePathname } from "next/navigation";
import { useEffect } from "react";

const OPEN =
  "width=device-width, initial-scale=1, maximum-scale=5, user-scalable=yes, viewport-fit=cover";
const LOCK = "width=device-width, initial-scale=1, maximum-scale=1";

function viewportMeta() {
  return document.querySelector('meta[name="viewport"]');
}

/** Snap back to 1x after navigation, then restore pinch-zoom. */
function snapToDefaultZoom() {
  const meta = viewportMeta();
  if (!(meta instanceof HTMLMetaElement)) return;
  if (document.activeElement instanceof HTMLElement) {
    document.activeElement.blur();
  }
  window.scrollTo(0, 0);
  meta.setAttribute("content", LOCK);
  window.setTimeout(() => {
    meta.setAttribute("content", OPEN);
  }, 80);
}

export function ViewportFix() {
  const pathname = usePathname();

  useEffect(() => {
    snapToDefaultZoom();
    const onPageShow = () => snapToDefaultZoom();
    window.addEventListener("pageshow", onPageShow);
    return () => window.removeEventListener("pageshow", onPageShow);
  }, [pathname]);

  return null;
}
