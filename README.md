# RENTO CRM

**Smart Rent Agreement Management.**

Internal CRM for **Online Rent Agreement Service** (Pune) — built with Next.js
(App Router), Supabase (Postgres + Auth + Storage), Tailwind CSS, and
shadcn/ui-style components.

- **Live app:** https://rento-crm-pune.netlify.app
- **Source:** https://github.com/rentdocp-glitch/rento
  (repo is still named `rento` on GitHub — renaming a GitHub repo needs
  account-admin access this session doesn't have; see `PROGRESS.md` for the
  one-click step to rename it to `rento-crm` if you want an exact match)
- **Database:** Supabase project "CRM Rentdoc" (`xqvkjzzcvajundvnwalb`), schema
  `rent_crm` — this is a dedicated project; it does **not** share a database
  with any other business.

## Stack

- **Framework:** Next.js 16 (App Router, TypeScript strict, Turbopack)
- **Database/Auth/Storage:** Supabase
- **Styling:** Tailwind CSS v4 + hand-built shadcn-style primitives in
  `src/components/ui`
- **Forms/validation:** React Hook Form + Zod
- **Hosting:** Netlify (continuous deployment from the `main` branch)
- **PWA:** installable on Android/desktop Chrome (manifest + service worker +
  icons in `public/`)

## Getting started (local development)

```bash
npm install
cp .env.example .env.local   # fill in NEXT_PUBLIC_SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY
npm run dev
```

See `SETUP_GUIDE.md` for the full first-time setup (Supabase, first admin
user, env vars, deployment).

## Project structure

```
src/
  app/                  routes (App Router)
    login/               auth
    dashboard/           home + live metrics
    customers/           Customers module
    properties/          Properties module
    leads/               Leads module
    agreements/          Agreements module
    documents/           Document/KYC module
    payments/            Payments & Expenses module
    tasks/               Tasks module
    staff/               Staff module
  components/
    ui/                  hand-built shadcn-style primitives
    layout/              sidebar, shell
    features/            feature-specific client components (forms, dialogs)
  lib/
    supabase/            browser/server/admin Supabase clients
    validation/          Zod schemas per module
    utils.ts             cn(), formatters
  types/
    database.ts          hand-written types matching the rent_crm schema
supabase/
  migrations/             versioned SQL migrations (applied to the live project)
```

## Known gotcha for future contributors

Don't use a generic `type TableDef<T> = { Row: T; Insert: Partial<T>; ... }`
helper when extending `src/types/database.ts`. It silently breaks
supabase-js's type inference — every `.from(...)` call resolves its Row type
to `never` with no error except at the call site. Each table's Row/Insert/Update
must be written out directly (as done currently), and the Row types themselves
must be `type X = {...}` (not `interface X {...}`).
