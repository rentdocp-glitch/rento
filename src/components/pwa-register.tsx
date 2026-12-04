"use client";

import { useEffect } from "react";

// Registers the service worker so the app is installable (and so
// PWABuilder can later package it into an Android APK/TWA). Client-only,
// no UI — just a side effect on mount.
export function PwaRegister() {
  useEffect(() => {
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("/sw.js").catch(() => {
        // Non-fatal — app still works without the service worker,
        // just won't be installable/offline-capable yet.
      });
    }
  }, []);

  return null;
}
