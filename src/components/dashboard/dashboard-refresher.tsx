"use client";

import { useEffect } from "react";
import { useRouter } from "next/navigation";

/**
 * The Dashboard shows live counts (customers, leads, agreements, tasks,
 * collections) that change constantly as staff add records on OTHER pages.
 *
 * Next.js's client-side Router Cache serves a previously-visited route
 * straight from in-memory browser state when the user returns to it via
 * browser/Android back navigation (or, in some cases, a shared-layout
 * revisit) — this reuse happens even though this page is
 * `export const dynamic = "force-dynamic"`, because that directive only
 * controls SERVER rendering, not the separate client navigation cache, and
 * back/forward navigation always reuses the cache regardless of the
 * `staleTimes` config.
 *
 * Symptom this fixes: open the app (Dashboard cached as the first screen) →
 * add a Customer/Lead/Agreement on another page → go back to Dashboard →
 * stats still show the old (stale) numbers until a hard refresh.
 *
 * Fix: force a fresh server round-trip every time this page is actually
 * shown — on mount, and again whenever the tab/app regains focus or
 * visibility (covers returning from Android's recent-apps / app switcher
 * too). Renders nothing.
 */
export function DashboardRefresher() {
  const router = useRouter();

  useEffect(() => {
    router.refresh();

    const refreshIfVisible = () => {
      if (document.visibilityState === "visible") router.refresh();
    };

    window.addEventListener("focus", router.refresh);
    document.addEventListener("visibilitychange", refreshIfVisible);
    return () => {
      window.removeEventListener("focus", router.refresh);
      document.removeEventListener("visibilitychange", refreshIfVisible);
    };
  }, [router]);

  return null;
}
