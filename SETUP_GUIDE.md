# RENTO CRM — Setup Guide

This guide covers first-time setup: cloning the project, connecting it to
Supabase, creating the first login, and running it locally or in production.
The live production app is already deployed — most people reading this only
need the "Creating more staff logins" and "Local development" sections.

## 1. What's already live

- **App:** https://rento-crm-pune.netlify.app
- **Database:** Supabase project "CRM Rentdoc" (`xqvkjzzcvajundvnwalb`)
- **Code:** https://github.com/rentdocp-glitch/rento (continuous deployment —
  every push to `main` rebuilds and republishes automatically)

You do not need to set any of this up again. The steps below are for a fresh
clone (local development, or rebuilding the hosting from scratch).

## 2. Local development

```bash
git clone https://github.com/rentdocp-glitch/rento.git
cd rento
npm install
cp .env.example .env.local
npm run dev
```

Fill in `.env.local`:

```
NEXT_PUBLIC_SUPABASE_URL=https://xqvkjzzcvajundvnwalb.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=<Supabase dashboard → Project Settings → API → anon public key>
SUPABASE_SERVICE_ROLE_KEY=<Supabase dashboard → Project Settings → API → service_role key>
```

The service role key is only needed for the Staff module (creating new staff
logins from inside the app). Everything else works without it.

## 3. Creating the first Super Admin (already done once — reference only)

There is no public sign-up page (staff-only CRM). To create the very first
user:

1. Supabase dashboard → **Authentication → Users → Add user** — create the
   owner's account with an email + password (the owner sets this password
   directly in the dashboard; it is never typed anywhere else).
2. Run this SQL once (Supabase SQL editor), replacing the UUID with the new
   user's `id` from the Auth Users list:

   ```sql
   insert into rent_crm.profiles (id, full_name, email, role, active)
   values ('<auth-user-uuid>', 'Owner Name', 'owner@example.com', 'super_admin', true);
   ```

3. Log in at `/login` with that email/password.

## 4. Creating more staff logins

Once a Super Admin or Manager is logged in, go to **Staff** in the sidebar →
**Add Staff**. This creates the Supabase Auth user and the matching
`rent_crm.profiles` row in one step (uses the service role key — see step 2
above if this fails with a missing-key error).

## 5. Installing as an app (PWA)

RENTO CRM is an installable Progressive Web App:

- **Android / desktop Chrome:** open the live URL → Chrome menu → "Add to
  Home screen" / "Install app".
- **Direct-install APK:** generated via PWABuilder for sideloading without
  the Play Store (see `PROGRESS.md` for current status).

## 6. Deploying from scratch (only needed if rebuilding hosting)

1. Create a Netlify site, link it to the GitHub repo (Project configuration
   → Developer settings → Repository → Link repository), branch `main`.
   Netlify auto-detects Next.js — no build settings to change.
2. Set environment variables on the Netlify site (Environment variables):
   `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, and
   optionally `SUPABASE_SERVICE_ROLE_KEY` if the Staff module's "create
   login" feature is needed on the deployed site.
3. If the Netlify project defaults to private (asks visitors to log in with
   a Netlify team account before they reach the app), turn that off under
   **Sharing & visitor access** — this is separate from the app's own
   Supabase login.

## 7. Database schema

See `supabase/migrations/` for the versioned SQL (applied in order). The
schema is fully documented inline in `src/types/database.ts`, which is the
source of truth the migrations were derived from.
