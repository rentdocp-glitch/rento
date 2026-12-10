/**
 * WhatsApp Cloud API webhook — Supabase Edge Function (Deno).
 *
 * STATUS: NOT DEPLOYED. This is illustrative source only, exactly like
 * ../functions/ai-calling-webhook.ts. It will only run once:
 *   1. The owner creates a Meta Business/WhatsApp Business Platform
 *      account and gets a test phone number (free tier — first 1,000
 *      service conversations/month are free, no DLT/140-series needed
 *      because WhatsApp is outside TRAI's telecom DLT rules).
 *   2. WHATSAPP_TOKEN and WHATSAPP_PHONE_NUMBER_ID secrets are set on
 *      this Supabase project.
 *   3. This function is deployed and its URL is registered as the
 *      webhook callback in the Meta developer dashboard.
 * None of those three steps has been done. Account creation and the
 * phone-number/business verification are the owner's own steps —
 * Claude does not create accounts or enter verification codes.
 *
 * Reuses the exact same conversation rules as conversation_flow.js
 * (ported to Deno/TS here so this file has no external dependency).
 */

// @ts-ignore - Deno global, present only in the Supabase Edge Function runtime
declare const Deno: any;

const WHATSAPP_TOKEN = Deno.env.get('WHATSAPP_TOKEN');
const PHONE_NUMBER_ID = Deno.env.get('WHATSAPP_PHONE_NUMBER_ID');
const SUPABASE_URL = Deno.env.get('SUPABASE_URL');
const SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');

function computeFeeBreakdown(monthlyRent: number, deposit: number, tenureMonths: number, serviceFee: number) {
  const totalRent = monthlyRent * tenureMonths;
  const notionalInterest = deposit * 0.10 * (tenureMonths / 12);
  const stampDuty = Math.round(0.0025 * (totalRent + notionalInterest));
  const registrationFee = 1000;
  const documentHandlingCharges = 300;
  const governmentTotal = stampDuty + registrationFee + documentHandlingCharges;
  const grandTotal = governmentTotal + Math.round(serviceFee);
  return { stampDuty, registrationFee, documentHandlingCharges, governmentTotal, serviceFee, grandTotal };
}

async function sendWhatsAppReply(toNumber: string, body: string) {
  // Illustrative only — not reachable until WHATSAPP_TOKEN/PHONE_NUMBER_ID exist.
  await fetch(`https://graph.facebook.com/v21.0/${PHONE_NUMBER_ID}/messages`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${WHATSAPP_TOKEN}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      messaging_product: 'whatsapp',
      to: toNumber,
      type: 'text',
      text: { body },
    }),
  });
}

/**
 * Meta's webhook calls this for every inbound WhatsApp message. The state
 * machine (which question comes next) is kept in a `whatsapp_sessions`
 * table, keyed by mobile number — same dedup-by-mobile principle as the
 * voice agent's `acquisition_contacts` lookup, so a returning customer
 * never starts a fresh duplicate lead.
 */
export default async function handler(req: Request): Promise<Response> {
  // Meta's webhook verification handshake (GET) — required once when
  // registering the webhook URL in the Meta dashboard.
  if (req.method === 'GET') {
    const url = new URL(req.url);
    const verifyToken = Deno.env.get('WHATSAPP_VERIFY_TOKEN');
    if (url.searchParams.get('hub.verify_token') === verifyToken) {
      return new Response(url.searchParams.get('hub.challenge'), { status: 200 });
    }
    return new Response('Forbidden', { status: 403 });
  }

  const payload = await req.json();
  const message = payload?.entry?.[0]?.changes?.[0]?.value?.messages?.[0];
  if (!message) return new Response('OK', { status: 200 }); // status/delivery callbacks, no reply needed

  const fromNumber: string = message.from;
  const text: string = message.text?.body ?? '';

  // Load or create this contact's session from Supabase (never a new
  // table row per message — dedup by mobile, same as the voice agent).
  // ... (fetch/update `whatsapp_sessions` row by mobile — omitted here;
  //      see PROPOSED_ai_calling_fields.sql.txt pattern for schema shape)

  // Business logic placeholder — mirrors conversation_flow.js state
  // machine. Never disclose computeFeeBreakdown()'s result to the
  // customer; it is written to the CRM lead record only.
  const reply = 'Namaste! (webhook stub — real state machine logic ported from conversation_flow.js goes here once this is deployed)';

  await sendWhatsAppReply(fromNumber, reply);
  return new Response('OK', { status: 200 });
}
