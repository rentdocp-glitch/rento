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

## Resolved blockers (previously open, now closed)
- Supabase org/project — connector reconnected to `doorsteprentagreement`, "CRM Rentdoc" project restored and is the permanent DB.
- GitHub repo — `rentdocp-glitch/rento` created and is the working repo; all code pushed.
- Account-wide free-tier 2-project limit — resolved by owner deleting two unrelated unused projects.
- "Account setup pending" login bug — root-caused to Data API Exposed Schemas/Tables not having actually saved on the project; fixed directly in the Supabase dashboard; confirmed working by the owner.

## Still open
- **Website source not in GitHub** — `rentdocp-glitch/doorsteprentagreement-website` repo exists but is empty; live site's actual source/hosting is elsewhere and not reachable from this session. A manual integration package (API spec + form field instructions) is prepared instead — see `WEBSITE_INTEGRATION.md`.

## Not yet built
- Document/KYC management UI (storage bucket + RLS already exist at the DB level; needs upload/list/view UI)
- Reports module (12 types, CSV/XLSX export)
- Bulk CSV/XLSX import wizard (~3,300 existing records)
- Website enquiry API (`/api/public/enquiries`, spec in `WEBSITE_INTEGRATION.md`)
- Automated tests
- Deployment (Vercel or similar free host)
- Final ZIP delivery package (README, SETUP_GUIDE, DATABASE_SCHEMA, DEPLOYMENT_GUIDE, WEBSITE_INTEGRATION, SECURITY_CHECKLIST, .env.example)
- `SUPABASE_SERVICE_ROLE_KEY` still needs to be filled in by the owner in their local `.env.local` (needed for Staff module's admin user creation)

_Last updated: 2026-12-05_
