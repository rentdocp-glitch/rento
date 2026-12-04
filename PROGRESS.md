# ARKO RENTO (Doorstep Rent Agreement CRM) — Progress

Project codename in this repo: `rent-agreement-crm`. Product/brand name: **Arko Rento** (same business: Doorstep Rent Agreement Service, Pune).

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
- PWA foundation: manifest.json, icons (placeholder "DRA" mark), service worker (network-first), register component — build clean

## In progress / blocked (owner action needed)
1. **Supabase org mismatch (blocking all live DB work)** — MCP connector is currently authorized only to org "Easy Deals Pune", not "doorsteprentagreement" (confirmed correct org by owner on 2026-12-04). Project "CRM Rentdoc" (ref `xqvkjzzcvajundvnwalb`) lives under doorsteprentagreement and cannot be reached until reconnected.
2. **GitHub repo** — no `arko-rento` or `rent-agreement-crm` repo exists yet under `rentdocp-glitch`. Needs name confirmation + approval before creation (owner's own instruction).
3. **Website source not in GitHub** — `rentdocp-glitch/doorsteprentagreement-website` repo exists but is empty. Live site's actual source/hosting is elsewhere; cannot inspect/integrate code directly. Will prepare a manual integration package (API spec + form field instructions) instead, per fallback rule.

## Not yet built
- Document/KYC management (Supabase Storage, signed URLs)
- Reports module (12 types, CSV/XLSX export)
- Bulk CSV/XLSX import wizard (~3,300 existing records)
- Website enquiry API + booking form
- Automated tests
- Final ZIP delivery package (README, SETUP_GUIDE, DATABASE_SCHEMA, DEPLOYMENT_GUIDE, WEBSITE_INTEGRATION, SECURITY_CHECKLIST, .env.example)

_Last updated: 2026-12-04_
