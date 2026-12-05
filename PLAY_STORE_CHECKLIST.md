# RENTO CRM — Play Store Readiness Checklist

Goal: get everything technically ready so that whenever the owner decides to publish, it's a
quick upload — not a rebuild. This checklist tracks what's done and what's left.

## ✅ Already done

- [x] App rebranded as **RENTO CRM** everywhere (UI, PWA manifest, favicon, docs).
- [x] App is a installable PWA (`public/manifest.json`, service worker, 192px + 512px icons).
- [x] Signed Android package generated via PWABuilder (Google Play tab, "New" signing key):
      `RENTO CRM.aab` (upload this to Play Console), `RENTO CRM.apk` (for direct testing/sideload),
      `signing.keystore` + `signing-key-info.txt` (**keep these forever** — every future update to
      the Play Store must be signed with this same key, or Google will reject it).
- [x] Privacy Policy page added at `/privacy-policy` (required by Play Console before publishing
      any app — especially one that handles ID documents like Aadhaar/PAN).
- [x] 512×512 app icon available (`public/icons/icon-512.png`) — reusable as the Play Store
      hi-res icon.

## 🔲 Still needed before the actual upload

1. **Digital Asset Links verification** (`assetlinks.json`)
   - PWABuilder generated this file in the same "Google Play package" download.
   - It must be hosted at: `https://rento-crm-pune.netlify.app/.well-known/assetlinks.json`
   - Until this is live, Android shows a browser-style address bar on top of the app, and Play
     Store will flag the app as "unverified".
   - **Owner action:** copy `assetlinks.json` from the Downloads package into the project folder
     so it can be added to the website and deployed.

2. **Google Play Developer account**
   - One-time $25 registration at https://play.google.com/console (owner's own Google account).
   - Not done yet — needed before any upload, test or production.

3. **Store listing content** (text/graphics Play Console will ask for):
   - Short description (max 80 characters)
   - Full description (max 4000 characters)
   - Feature graphic: 1024×500 px banner image
   - At least 2 phone screenshots (RENTO CRM dashboard, customers list, etc. — easy to capture
     once the app is installed)
   - App category: Business
   - Content rating questionnaire (straightforward — no ads, no user-generated public content)
   - Target audience: not for children

4. **Decide distribution type**
   - Since RENTO CRM is an **internal staff tool** (not for the public), the owner may prefer:
     - **Internal testing track** on Play Console (invite only staff by email) — simplest, fully
       private, no public store listing needed, OR
     - **Unlisted/private app** via Google's "Managed Google Play" for organizations, OR
     - A full public listing (if the owner later wants to offer this CRM as a product to other
       rent-agreement businesses).
   - This decision doesn't block any of the technical prep above — it only affects the final
     Play Console publishing step.

5. **Version bump process for future updates**
   - Every time the app is updated, PWABuilder regenerates the `.aab` with the correct Package ID
     (`app.netlify.rento_crm_pune.twa`) — must always be signed with the same `signing.keystore`
     saved in step above, with an increasing version code.

## When ready to actually publish

Once items 1–4 above are ready, publishing is just:
Play Console → Create app → upload `RENTO CRM.aab` → fill listing fields → submit for review.
No further app rebuilding needed at that point.
