# Rento (Doorstep Rent Agreement CRM) — Progress

Project codename in this repo: `rent-agreement-crm`. Product name: **Rento** (same business: Online Rent Agreement Service, Pune). GitHub: `rentdocp-glitch/rento`. Supabase project: "CRM Rentdoc" (ref `xqvkjzzcvajundvnwalb`) under the `doorsteprentagreement` org — this is the single, permanent database for all CRM work.

## Completed (verified: tsc + eslint + next build all clean)
- Next.js 16 App Router + TypeScript + Tailwind + shadcn/ui scaffold
- Supabase Auth login, role-aware middleware
- Dashboard (basic KPIs)
- Customers module (CRUD, find-by-mobile)
- Properties module (CRUD, owner link)
- Leads module (sources, 10-stage status workflow, assignment)
- Agreements module (full workflow, owner+tenant via agreement_parties, auto agreement_number `DRA-<year>-<seq>`)
- Tasks module (assignment, due dates, priority, status)
- Staff module (role-gated: super_admin/manager only, temp-password provisioning via Supabase Admin API)
- Payments & Expenses module (two-tab, role-gated: super_admin/manager/accounts, collected vs expense summary cards)
- PWA foundation: manifest.json, Rento icons, service worker (network-first), register component — build clean
- Full `rent_crm` Postgres schema live on the dedicated Supabase project: 12 tables, enums, RLS policies, helper functions, table grants, private `documents` storage bucket + RLS — all three migrations committed under `supabase/migrations/`
- First Super Admin account bootstrapped and login working end-to-end against the live project
- Document/KYC management module (upload to private Storage bucket, view via signed URL, verify/reject workflow, delete — gated to super_admin/manager for verify/delete)

## Resolved blockers (previously open, now closed)
- Supabase org/project — connector reconnected to `doorsteprentagreement`, "CRM Rentdoc" project restored and is the permanent DB.
- GitHub repo — `rentdocp-glitch/rento` created and is the working repo; all code pushed.
- Account-wide free-tier 2-project limit — resolved by owner deleting two unrelated unused projects.
- "Account setup pending" login bug — root-caused to Data API Exposed Schemas/Tables not having actually saved on the project; fixed directly in the Supabase dashboard; confirmed working by the owner.

## Still open
- **Website source not in GitHub** — `rentdocp-glitch/doorsteprentagreement-website` repo exists but is empty; live site's actual source/hosting is elsewhere and not reachable from this session. A manual integration package (API spec + form field instructions) is prepared instead — see `WEBSITE_INTEGRATION.md`.
- **Deployment — two manual steps need the owner, both one-time:**
  1. Netlify site **`rento-crm`** is created (team: evyronpune-ops) with `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` already set. It has **not been deployed yet** — this sandbox's network policy blocks outbound calls to `api.netlify.com` / `mcp.netlify.com`, so the automated upload-and-build step can't run from here. Fix: in the Netlify dashboard for `rento-crm`, go to **Project configuration → Build & deploy → Continuous deployment → Link repository**, and connect GitHub repo `rentdocp-glitch/rento` (branch `main`). That one link also turns on auto-deploy on every future push — better than a one-off manual deploy.
  2. This Netlify team's new-project default is **private** (visitors are asked to log in with Netlify team SSO before they even reach the app). That's a security setting only the owner should decide on, so it was left as-is. Once staff need to open the live CRM link directly: Project configuration → **Sharing & visitor access** → turn off "Require team login" for this site. (This is separate from the app's own Supabase login — staff would still need their CRM account either way.)
  - `SUPABASE_SERVICE_ROLE_KEY` is intentionally not set on Netlify either (never shared with this session) — needed only for the Staff module's "create login" button; add it in Netlify dashboard → Environment variables whenever that's wanted.

## Not yet built
- Reports module (12 types, CSV/XLSX export)
- Bulk CSV/XLSX import wizard (~3,300 existing records)
- Website enquiry API (`/api/public/enquiries`, spec in `WEBSITE_INTEGRATION.md`)
- Automated tests
- Final ZIP delivery package (README, SETUP_GUIDE, DATABASE_SCHEMA, DEPLOYMENT_GUIDE, WEBSITE_INTEGRATION, SECURITY_CHECKLIST, .env.example)
- `SUPABASE_SERVICE_ROLE_KEY` still needs to be filled in by the owner in their local `.env.local` (needed for Staff module's admin user creation)

_Last updated: 2026-12-05_
