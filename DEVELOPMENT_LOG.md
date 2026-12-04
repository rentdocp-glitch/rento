# Development Log

Running log of what's built, what's pending, and decisions made — kept so
work can resume cleanly across sessions.

## 2026-12-04

### Infrastructure
- Supabase: used existing project `waxmsqwuchsijmssqscu` (org `rentdocp-glitch`,
  account rentdocp@gmail.com), free-tier project-creation limit made a second
  project impossible. Created a dedicated `rent_crm` schema instead — fully
  isolated from the `public` schema (the unrelated Easy Deals business).
- Applied 6 migrations: schema+enums, profiles/customers/properties,
  leads/agreements/agreement_parties, documents/tasks/payments/expenses,
  activity_logs/settings+triggers, RLS policies (all 12 tables, role-based).
- **Pending manual step:** expose `rent_crm` schema via Supabase dashboard
  (Project Settings → API → Exposed schemas) — not possible via available
  tools, must be done once by the account owner.
- GitHub: repo `rentdocp-glitch/rent-agreement-crm` requested from owner,
  not yet created — code is being built locally in the meantime per the
  master spec's Phase 1 instruction (don't block on this).

### App scaffold
- Next.js 16 (App Router, TS strict, Turbopack), Tailwind v4.
- shadcn CLI (`npx shadcn init`) failed — `ui.shadcn.com` isn't on this
  sandbox's network allowlist. Built shadcn-style primitives by hand instead
  (Button, Card, Input, Label, Badge, Table, Select, Dialog, Tabs) — same
  API shape, so if the CLI becomes reachable later these can be swapped
  without touching call sites.
- Removed `next/font/google` (Geist) from the root layout — Google Fonts
  isn't reachable from this sandbox either, and would break `npm run build`
  here. Using system font stack instead. Not a problem on Vercel (which can
  reach Google Fonts), so this can be switched back once deployed, or left
  as-is for a slightly faster/no-FOUT-risk font load.
- Disabled `cacheComponents` in `next.config.ts`: Next 16's new default
  caching model expects most routes to be statically cacheable, which
  fights an app where nearly every page reads live per-request data.
  Ran the `middleware-to-proxy` codemod (Next 16 renamed the convention):
  `src/middleware.ts` → `src/proxy.ts`.
- Found and fixed a real supabase-js type-inference bug: a generic
  `TableDef<T>` helper (or even a named `interface` used as a table's `Row`)
  makes every `.from(...)` call resolve to `never` with no visible error at
  the type's own definition — only at call sites, which is hard to trace
  back. Fixed by writing each table's Row/Insert/Update out explicitly as
  `type X = {...}` object types. Documented in README so it isn't
  reintroduced later.

### Modules built (MVP vertical slice)
- **Auth:** `/login` (email/password via Supabase Auth), `/proxy.ts` (Next's
  middleware-equivalent) protects everything else and redirects
  logged-in users away from `/login`. Dashboard layout checks for an active
  `rent_crm.profiles` row and shows a friendly "contact Super Admin" message
  if one doesn't exist yet or is inactive, rather than crashing.
- **Dashboard (`/dashboard`):** live counts (customers, active leads, open
  agreements, agreements expiring in 30 days, open tasks, this month's
  payment total) plus recent leads and upcoming tasks — all queried live,
  nothing hardcoded.
- **Customers (`/customers`):** list with search (name/mobile/locality), add
  dialog with Zod validation and duplicate-mobile detection (warns and
  requires an explicit "create anyway" before inserting a second record with
  the same mobile number).
- **Properties (`/properties`):** list with search, add dialog. Owner is
  linked by mobile number — if no matching customer exists yet, a bare owner
  record is auto-created (staff can fill in details later from Customers).
- **Leads (`/leads`):** list, add dialog (find-or-create customer by
  mobile, same pattern as Properties), inline status dropdown that updates
  immediately without a page reload. `?filter=followup` query param
  supported (used by the dashboard's "Open Tasks"/follow-up links).

Verified after each change: `npx tsc --noEmit`, `npx eslint src`, and a full
`npm run build` all pass clean as of this entry.

### Not yet built (per the master spec)
- Properties/Customers CSV & Excel bulk-import wizard (needed to migrate the
  ~3,300 existing landlord leads + Sheet1 customer/agreement records from
  Google Sheets)
- Agreements module (the 10-stage registration workflow, appointment
  scheduling, registration reference tracking)
- Documents/KYC module + Supabase Storage private buckets + signed URLs
- Payments/Expenses module (accounts-role UI)
- Tasks module UI (schema + RLS exist; dashboard reads from it, but there's
  no page to create/manage tasks yet)
- Staff module (role management UI — right now, staff rows are inserted
  directly via SQL; see README "Creating the first Super Admin")
- Reports (12 report types from the spec)
- App icons for the PWA manifest (`public/icons/icon-192.png`,
  `icon-512.png` — manifest.json references them but the files don't exist
  yet; need the business logo)
- Automated tests (unit/integration/e2e — Phase 17 of the spec)
- Deployment to Vercel (blocked on the GitHub repo; Vercel project itself
  not yet created either)
- Data migration from Google Sheets into `rent_crm.*` tables
