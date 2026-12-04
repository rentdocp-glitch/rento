# Website Integration Guide — doorsteprentagreement.online → Arko Rento CRM

## Current state of the live website (verified by inspecting the live page, 2026-12-04)

- No enquiry/contact form exists today. There is no `<form>`, no name/mobile fields, and no API endpoint.
- The Fee Calculator (monthly rent, deposit, months, area, optional multi-year) computes stamp duty + fees client-side and shows a "Send This Estimate on WhatsApp" button.
- All WhatsApp/Call CTAs ("Chat on WhatsApp", "Get Started on WhatsApp", "Call Us", "Call Now") currently use placeholder `href="#"` — they are not wired to a real WhatsApp deep link yet, except the footer's `tel:+919356221329` and `mailto:rentdocp@gmail.com`.
- The website's own source code is not in the `rentdocp-glitch/doorsteprentagreement-website` GitHub repo (it exists but is empty), so it is hosted/managed separately. This guide is written for whoever maintains that code.

## What to add (no redesign needed — preserves existing layout, calculator and pricing logic)

### 1. Wire the existing WhatsApp buttons properly (quick win, no CRM needed)
Replace every placeholder `href="#"` WhatsApp button with:
```
https://wa.me/919356221329?text=<url-encoded message>
```
For the calculator's "Send This Estimate" button, build the message from the calculator's own state, e.g.:
```
Hi, I want a rent agreement. Rent: ₹{rent}, Deposit: ₹{deposit}, Duration: {months} months, Area: {area}.
```

### 2. Add a small booking/enquiry form (new, optional but recommended)
Fields:
- Customer name (text, required)
- Mobile number (tel, required, validate `^[6-9]\d{9}$`)
- Owner / Tenant (radio, required)
- Locality (text or dropdown of served areas, required)
- Monthly rent (number, optional — can prefill from calculator)
- Deposit (number, optional — can prefill from calculator)
- Agreement duration in months (number, default 11)
- New agreement / Renewal (radio)
- Preferred appointment date (date, optional)
- Consent checkbox: "I agree to be contacted about this enquiry" (required)

On submit: POST JSON to the CRM's enquiry API (below). On success, show a thank-you message with the returned booking reference, and optionally also open the WhatsApp deep link with a summary so the customer has a copy too.

### 3. CRM enquiry API (to be hosted with the CRM once deployed)
```
POST /api/public/enquiries
Content-Type: application/json

{
  "name": "string, required",
  "mobile": "string, required, 10 digits starting 6-9",
  "party_type": "owner" | "tenant",
  "locality": "string, required",
  "monthly_rent": "number, optional",
  "deposit": "number, optional",
  "duration_months": "number, optional, default 11",
  "is_renewal": "boolean, optional, default false",
  "preferred_date": "YYYY-MM-DD, optional",
  "consent": "boolean, required, must be true"
}
```
Server-side behaviour (already specced for the CRM build):
- Validate all fields (Zod schema).
- Rate-limit / basic spam prevention (e.g. reject >3 submissions from the same mobile within 10 minutes).
- Look up `customers` by mobile; reuse existing record if found, else create one.
- Create a `leads` row with `source = "Website"`, `status = "New"`.
- Return `{ "success": true, "booking_reference": "ENQ-<year>-<seq>" }` or `{ "success": false, "errors": {...} }`.
- No API key is required for this public endpoint, but it is rate-limited and only ever creates a lead — it cannot read, update or delete anything else.

### 4. Rollout safety
- Build and test this on a staging/preview copy of the site first.
- Do not change the fee calculator's pricing logic — only wire its existing output into the new WhatsApp link / booking form.
- No DNS or production deploy changes without the owner's explicit go-ahead.

## Status
This is a ready-to-hand-off spec for whoever maintains the website's code (the source wasn't reachable from this session). The CRM-side API (`/api/public/enquiries`) will be implemented once the CRM itself is live — tracked in `PROGRESS.md`.
