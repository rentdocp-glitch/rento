# Doorstep Rent Agreement CRM

Internal CRM for **Doorstep Rent Agreement Service** (Pune) — built with Next.js
(App Router), Supabase (Postgres + Auth), Tailwind CSS, and shadcn/ui-style
components.

## Stack

- **Framework:** Next.js 16 (App Router, TypeScript strict, Turbopack)
- **Database/Auth:** Supabase — project `waxmsqwuchsijmssqscu`, schema `rent_crm`
  (kept completely separate from the `public` schema, which belongs to the
  unrelated "Easy Deals" resale-property business in the same Supabase org)
- **Styling:** Tailwind CSS v4 + hand-built shadcn-style primitives in
  `src/components/ui` (the shadcn CLI can't reach `ui.shadcn.com` from this
  sandbox's network allowlist, so components were written by hand instead of
  generated — functionally identical)
- **Forms/validation:** React Hook Form + Zod
- **Charts:** Recharts (not wired up yet — Reports module is pending)
- **Import/export:** xlsx
- **Hosting (planned):** Vercel

## Why a schema, not a separate Supabase project

This Supabase organization is on the free tier, which allows only one free
project. Rather than paying for a second project, this CRM lives in its own
Postgres **schema** (`rent_crm`) inside the existing project. Every table,
type, and function is namespaced under `rent_crm.*` and has its own
Row-Level-Security policies — there is no overlap with the other business's
`public.*` tables.

**One manual step required once:** in the Supabase dashboard, under
*Project Settings → API → Exposed schemas*, add `rent_crm` to the list (it
only has `public` by default). Until that's done, `supabase-js` calls from
this app will fail with a "schema must be one of the following" error, even
though the tables and RLS policies exist and are correct. This can't be done
via the available automation tools — it's a one-time dashboard setting.

## Getting started

```bash
npm install
cp .env.example .env.local   # fill in NEXT_PUBLIC_SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY
npm run dev
```

### Creating the first Super Admin

There is no public sign-up page (staff-only CRM). To create the first user:

1. In the Supabase dashboard, go to Authentication → Users → Add user,
   create the owner's account with an email + password.
2. Run this SQL once (Supabase SQL editor), replacing the UUID with the new
   user's `id` from the Auth Users list:

   ```sql
   insert into rent_crm.profiles (id, full_name, email, role, active)
   values ('<auth-user-uuid>', 'Owner Name', 'owner@example.com', 'super_admin', true);
   ```

3. Log in at `/login` with that email/password.

Every other staff member is added the same way (by a Super Admin, from the
Staff module once it's built — for now, directly via SQL).

## Project structure

```
src/
  app/                  routes (App Router)
    login/              auth
    dashboard/           home + live metrics
    customers/           Customers module
    properties/          Properties module
    leads/                Leads module
    ...                   (agreements, documents, payments, tasks, staff,
                           reports, settings — not yet built, see
                           DEVELOPMENT_LOG.md)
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
  migrations/             (see Supabase project directly — migrations were
                           applied via MCP tools during development; see
                           DEVELOPMENT_LOG.md for the exact SQL)
```

## Known gotcha for future contributors

Don't use a generic `type TableDef<T> = { Row: T; Insert: Partial<T>; ... }`
helper when extending `src/types/database.ts`. It silently breaks
supabase-js's type inference — every `.from(...)` call resolves its Row type
to `never` with no error except at the call site. The cause: supabase-js's
internal `Schema extends GenericSchema` conditional-type check doesn't
resolve correctly through a generic type alias in this nesting. Each table's
Row/Insert/Update must be written out directly (as done currently), and the
Row types themselves must be `type X = {...}` (not `interface X {...}` —
interfaces hit the same inference bug when referenced as a `Row`).
