// Minimal service worker — required for PWA installability (and for
// PWABuilder/Bubblewrap to package this as an Android APK/TWA later).
// Intentionally simple: network-first, no offline page yet. Can be
// expanded later (offline fallback, background sync for queued form
// submissions) once the core app is stable.

const CACHE_NAME = "rent-crm-shell-v1";
const SHELL_ASSETS = ["/manifest.json", "/icons/icon-192.png", "/icons/icon-512.png"];

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => cache.addAll(SHELL_ASSETS))
  );
  self.skipWaiting();
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k)))
      )
  );
  self.clients.claim();
});

self.addEventListener("fetch", (event) => {
  // Network-first for everything (this is a live-data CRM, not a
  // content site) — only fall back to cache for the app-shell assets
  // above if the network is unavailable.
  if (event.request.method !== "GET") return;
  event.respondWith(
    fetch(event.request).catch(() => caches.match(event.request))
  );
});
