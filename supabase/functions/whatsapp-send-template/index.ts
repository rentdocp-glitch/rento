// RENTO CRM — WhatsApp template sender
//
// Sends an approved Cloud-API template (WABA "Easy Deals", number 9637377179)
// to a batch of acquisition_contacts rows, and marks each one `Campaign Sent`
// on success. Called from the CRM (Acquisition page) and the mobile app's
// Acquisition screen, authenticated with the logged-in staff member's JWT
// (verify_jwt: true).
//
// Inactive until the owner adds these Supabase Edge Function secrets
// (separate from the AI-reply bot's WHATSAPP_* secrets, which belong to the
// main business number 93562 21329 — this template lives on a different
// WABA/number):
//   WHATSAPP_TEMPLATE_ACCESS_TOKEN     - System User permanent access token for
//                                        the "Easy Deals" WABA (2116012342361890)
//   WHATSAPP_TEMPLATE_PHONE_NUMBER_ID  - phone_number_id for 9637377179
//
// Request body: { "contact_ids": ["uuid", ...], "template"?: string }
// (max 50 contact_ids per call — keep batches small and spread across the
// day; Meta also enforces its own messaging limits). `template` is optional
// and defaults to the original `flat_rented_check_mr`; see ALLOWED_TEMPLATES
// below for every template this function is allowed to send and how to build
// its components. Caller picks the template (16 Dec 2026, mobile app
// dropdown) — this function does not check Meta's own approval status before
// sending; if the chosen template isn't Meta-approved yet, that single send
// just comes back `failed` with Meta's own error message, same as any other
// per-contact failure.
// Response: { sent, failed, skipped, details: [...] }

import { createClient } from 'jsr:@supabase/supabase-js@2';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
const SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const WA_ACCESS_TOKEN = Deno.env.get('WHATSAPP_TEMPLATE_ACCESS_TOKEN') ?? '';
const WA_PHONE_NUMBER_ID = Deno.env.get('WHATSAPP_TEMPLATE_PHONE_NUMBER_ID') ?? '';

const DEFAULT_TEMPLATE = 'flat_rented_check_mr';
const MAX_BATCH = 50;

// Every template this function is allowed to send, and how its body
// components must be built. `hasNameVariable: true` means the template's
// body has a {{1}} placeholder for the contact's owner name (like the
// original flat_rented_check_mr); `false` means the body has no variables at
// all (like the 16 Dec rent_agreement_service_info_v4_mr rewrite), so no body
// component is sent. Neither template's buttons carry dynamic text, so no
// button components are needed either way.
const ALLOWED_TEMPLATES: Record<string, { language: string; hasNameVariable: boolean }> = {
  flat_rented_check_mr: { language: 'mr', hasNameVariable: true },
  rent_agreement_service_info_v4_mr: { language: 'mr', hasNameVariable: false },
};

// IMPORTANT: app tables live in the "rent_crm" schema, not "public" — must
// be set explicitly or every .from(...) call fails with "Could not find the
// table 'public.X' in the schema cache".
const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, { db: { schema: 'rent_crm' } });

type ContactRow = {
  id: string;
  owner_name: string | null;
  phone: string | null;
  phone_digits: string | null;
  opted_out: boolean | null;
  acquisition_status: string | null;
  contact_notes: string | null;
};

function toE164(raw: string | null, digits: string | null): string | null {
  const d = (digits || raw || '').replace(/\D/g, '');
  const last10 = d.slice(-10);
  if (last10.length !== 10) return null;
  return `91${last10}`; // India country code
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method Not Allowed' }), { status: 405 });
  }
  if (!WA_ACCESS_TOKEN || !WA_PHONE_NUMBER_ID) {
    return new Response(
      JSON.stringify({
        error:
          'Not configured yet: WHATSAPP_TEMPLATE_ACCESS_TOKEN / WHATSAPP_TEMPLATE_PHONE_NUMBER_ID secrets are missing. Add them in Supabase Edge Function secrets first.',
      }),
      { status: 503, headers: { 'Content-Type': 'application/json' } },
    );
  }

  let body: any;
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: 'Bad Request: expected JSON body with contact_ids' }), { status: 400 });
  }

  const contactIds: string[] = Array.isArray(body?.contact_ids) ? body.contact_ids : [];
  if (contactIds.length === 0) {
    return new Response(JSON.stringify({ error: 'contact_ids (array) is required' }), { status: 400 });
  }
  if (contactIds.length > MAX_BATCH) {
    return new Response(
      JSON.stringify({ error: `Max ${MAX_BATCH} contacts per call — send in smaller batches.` }),
      { status: 400 },
    );
  }

  const templateName: string = typeof body?.template === 'string' && body.template.trim() ? body.template.trim() : DEFAULT_TEMPLATE;
  const templateConfig = ALLOWED_TEMPLATES[templateName];
  if (!templateConfig) {
    return new Response(
      JSON.stringify({ error: `Unknown template "${templateName}". Allowed: ${Object.keys(ALLOWED_TEMPLATES).join(', ')}` }),
      { status: 400 },
    );
  }

  const { data: contacts, error: fetchErr } = await admin
    .from('acquisition_contacts')
    .select('id, owner_name, phone, phone_digits, opted_out, acquisition_status, contact_notes')
    .in('id', contactIds);

  if (fetchErr) {
    return new Response(JSON.stringify({ error: fetchErr.message }), { status: 500 });
  }

  const details: Array<{ id: string; status: 'sent' | 'failed' | 'skipped'; reason?: string }> = [];
  let sent = 0;
  let failed = 0;
  let skipped = 0;

  for (const contact of (contacts ?? []) as ContactRow[]) {
    if (contact.opted_out) {
      details.push({ id: contact.id, status: 'skipped', reason: 'opted_out' });
      skipped++;
      continue;
    }
    const to = toE164(contact.phone, contact.phone_digits);
    if (!to) {
      details.push({ id: contact.id, status: 'skipped', reason: 'no valid phone number' });
      skipped++;
      continue;
    }

    const ownerName = (contact.owner_name || '').trim() || 'ग्राहक';

    try {
      const components = templateConfig.hasNameVariable
        ? [{ type: 'body', parameters: [{ type: 'text', text: ownerName }] }]
        : undefined;

      const res = await fetch(`https://graph.facebook.com/v21.0/${WA_PHONE_NUMBER_ID}/messages`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${WA_ACCESS_TOKEN}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          messaging_product: 'whatsapp',
          to,
          type: 'template',
          template: {
            name: templateName,
            language: { code: templateConfig.language },
            ...(components ? { components } : {}),
          },
        }),
      });
      const json = await res.json().catch(() => ({}));

      if (res.ok) {
        const stamp = new Date().toLocaleString('en-IN', { timeZone: 'Asia/Kolkata' });
        const note = `[WA Template ${stamp}] ${templateName} sent`;
        const combinedNotes = contact.contact_notes ? `${contact.contact_notes}\n${note}` : note;
        await admin
          .from('acquisition_contacts')
          .update({
            acquisition_status: 'Campaign Sent',
            last_contact_at: new Date().toISOString(),
            contact_notes: combinedNotes,
          })
          .eq('id', contact.id);
        details.push({ id: contact.id, status: 'sent' });
        sent++;
      } else {
        const reason = json?.error?.message || `HTTP ${res.status}`;
        details.push({ id: contact.id, status: 'failed', reason });
        failed++;
      }
    } catch (err) {
      details.push({ id: contact.id, status: 'failed', reason: String(err) });
      failed++;
    }
  }

  return new Response(JSON.stringify({ sent, failed, skipped, details }), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
});
