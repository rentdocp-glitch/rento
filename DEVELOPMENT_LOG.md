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
- Reports (12 report types from the spec)
- Documents/KYC module + Supabase Storage private buckets + signed URLs
- App icons for the PWA manifest (`public/icons/icon-192.png`,
  `icon-512.png` — manifest.json references them but the files don't exist
  yet; need the business logo)
- Automated tests (unit/integration/e2e — Phase 17 of the spec)
- Deployment to Vercel (blocked on the GitHub repo; Vercel project itself
  not yet created either)
- Data migration from Google Sheets into `rent_crm.*` tables

## 2026-12-04 (session 2) — Local environment + four more modules

### Local Windows environment set up
- Connected the user's Windows machine folder
  (`C:\Users\Ashok\OneDrive\Desktop\Rent Agreemnet CRM`) via Remote Control.
- Upgraded Node.js on that machine from v19.8.1 (EOL, below Next 16's
  minimum) to v26.14.0 LTS.
- Transferred the full source tree there (tarball → extract), ran
  `npm install` (hit PowerShell's default script-execution policy blocking
  npm's `.ps1` shim — fixed with
  `Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser`),
  confirmed `npm run dev` boots cleanly on `localhost:3000`.
- Claude Code's VS Code extension (v2.1.336) was already installed there;
  the `claude` CLI is not, but isn't required since the extension works
  independently.

### Modules built this session
- **Agreements (`/agreements`):** list with owner/tenant/property joins,
  expiring-in-30-days badge, add dialog (pick an existing property with an
  owner already set; tenant is found-or-created by mobile, same pattern as
  Leads/Properties), auto-generated `agreement_number` (`DRA-<year>-<seq>`),
  `end_date` computed from `start_date` + `duration_months`, writes both the
  denormalized `owner_id`/`tenant_id` columns and matching
  `agreement_parties` rows (for future multi-party support), inline status
  dropdown (11-stage workflow).
- **Tasks (`/tasks`):** list sorted by due date, add dialog (title, due
  date, priority, optional assignee from active staff — defaults to the
  creator), inline status dropdown (open/in_progress/done/cancelled).
- **Staff (`/staff`):** restricted to super_admin/manager. Add Staff creates
  a real Supabase Auth user via the admin client
  (`auth.admin.createUser`, `email_confirm: true`) plus the matching
  `profiles` row in one action, and shows the generated temporary password
  once (copy button) so the admin can send it over WhatsApp — no SMTP/email
  sending required. Inline role and active/inactive dropdowns for existing
  staff.
- **Payments & Expenses (`/payments`):** restricted to
  super_admin/manager/accounts. Two-tab page (Payments / Expenses) with
  running totals (collected vs. expenses) at the top. Payment form picks an
  agreement (tenant auto-derived from the agreement). Expense form is a
  flat category/amount/date/description entry.

### Another supabase-js type gotcha found (and fixed)
Building the Agreements list query (which embeds two different aliased
`customers` relations — `owner:customers!agreements_owner_id_fkey(...)` and
`tenant:customers!agreements_tenant_id_fkey(...)` — plus a `properties`
embed) initially resolved to `GenericStringError` everywhere, same
unhelpful symptom as the earlier `never`-row bug. Root cause this time was
different and much simpler: the `.select(...)` string was built with `+`
string concatenation across multiple lines. That turns the argument from a
string **literal** type into a plain widened `string`, and supabase-js's
select-string parser needs a literal to statically infer embedded relation
shapes — lose the literal, inference silently gives up. Fix: write the
whole `.select(...)` argument as one single string (template literal is
fine; concatenation is not). Added FK `Relationships` entries for
`agreements` (→ properties, → customers ×2 for owner/tenant),
`agreement_parties`, `payments` (→ agreements, → customers) and `tasks`
(→ profiles for `assigned_to`) to `database.ts` to support these embeds.

### Not yet built (per the master spec) — unchanged from above except:
Agreements, Tasks, Staff, and Payments/Expenses are now done. Still
pending: Documents/KYC + Storage, Reports, PWA icons, automated tests,
Vercel deployment, GitHub push (repo still needs to be created — see
"blockers" below), and the CSV/Excel bulk-import wizard for the ~3,300
existing leads/customers in Google Sheets.

### Known blockers (owner-only, not something this session can resolve)
- **GitHub repo**: `rentdocp-glitch/rent-agreement-crm` still doesn't exist
  on GitHub — only the owner can create it (an MCP credential can attach an
  existing repo, not create a new one). Once created, the local commits are
  ready to push.
- **Supabase project access**: the Supabase MCP connector's authorized
  organization has moved around across this session (`doorsteprentagreement`
  → `Easy Deals Pune` → back) depending on which org the user picks during
  each OAuth re-authorization. The `rent_crm` schema with all 12 tables +
  RLS was built earlier against project `waxmsqwuchsijmssqscu`, but that
  project ref is not visible under either org as currently authorized —
  only `CRM Rentdoc` (under `doorsteprentagreement`, paused/INACTIVE) and
  `EasyDeals` / `QueueUp Salons` (under `Easy Deals Pune`) are. The user
  confirmed `doorsteprentagreement` is the correct business org going
  forward. `CRM Rentdoc` needs to be restored (Supabase free tier allows 2
  active projects account-wide; currently only `EasyDeals` is active, so
  restoring should succeed once the connector is re-pointed at
  `doorsteprentagreement`). Until that's done and `.env.local` is wired up
  with real project keys, the app runs locally but every Supabase call will
  fail — this does not block building more UI, only testing against real
  data.
