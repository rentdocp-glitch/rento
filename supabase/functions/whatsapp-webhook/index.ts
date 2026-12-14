// RENTO AI — WhatsApp Cloud API webhook
//
// This function is code-complete but INACTIVE until the owner supplies real
// Meta WhatsApp Business credentials as Supabase Edge Function secrets:
//   WHATSAPP_VERIFY_TOKEN     - any string you choose, used during webhook setup in Meta
//   WHATSAPP_ACCESS_TOKEN     - System User permanent access token from Meta Business Manager
//   WHATSAPP_PHONE_NUMBER_ID  - the WhatsApp Business phone number's ID (from Meta)
//   ANTHROPIC_API_KEY         - (optional) to let RENTO AI draft replies with Claude.
//                               Without it, the function logs the message and notifies staff,
//                               but does not auto-reply (ai_settings.ai_enabled gates this too).
//
// 14 Dec 2026: added handling for interactive quick-reply BUTTON clicks coming from the
// flat_rented_check_mr marketing template (WABA "Easy Deals", number 9637377179). A button
// click updates the matching acquisition_contacts row's status directly — it does not need
// any of the AI-reply secrets above, only normal Supabase access (already configured).
//
// Until the AI-reply secrets exist, GET verification will fail (Meta can't finish webhook setup)
// and POST calls can't arrive at all (Meta never calls a webhook it couldn't verify).
// Nothing here runs against real customers until the owner completes Meta's own setup.

import { createClient } from 'jsr:@supabase/supabase-js@2';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
const SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const VERIFY_TOKEN = Deno.env.get('WHATSAPP_VERIFY_TOKEN') ?? '';
const WA_ACCESS_TOKEN = Deno.env.get('WHATSAPP_ACCESS_TOKEN') ?? '';
const WA_PHONE_NUMBER_ID = Deno.env.get('WHATSAPP_PHONE_NUMBER_ID') ?? '';
const ANTHROPIC_API_KEY = Deno.env.get('ANTHROPIC_API_KEY') ?? '';

// IMPORTANT: this project's app tables live in the "rent_crm" schema, not
// "public" — the client must be told that explicitly or every .from(...)
// call fails with "Could not find the table 'public.X' in the schema cache".
const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, { db: { schema: 'rent_crm' } });

const HANDOVER_KEYWORDS_FALLBACK = ['human', 'staff', 'agent', 'manager', 'complaint'];

// Button-reply → acquisition_contacts.acquisition_status mapping for the
// flat_rented_check_mr template's 3 quick-reply buttons.
type ButtonOutcome = { status: string; note: string; optOut?: boolean };
const BUTTON_OUTCOMES: Record<string, ButtonOutcome> = {
  interested: { status: 'Interested', note: 'Interested (हो, माहिती हवी आहे)' },
  callback: { status: 'Follow-up', note: 'Callback requested (नंतर संपर्क करा)' },
  not_interested: { status: 'Not Interested', note: 'Not interested (गरज नाही)', optOut: true },
};

function classifyButton(title: string, id: string): ButtonOutcome | null {
  const t = (title || '').trim();
  const low = `${t} ${id || ''}`.toLowerCase();
  if (t.includes('हो') && t.includes('माहिती')) return BUTTON_OUTCOMES.interested;
  if (t.includes('नंतर')) return BUTTON_OUTCOMES.callback;
  if (t.includes('गरज')) return BUTTON_OUTCOMES.not_interested;
  if (low.includes('interested') && !low.includes('not')) return BUTTON_OUTCOMES.interested;
  if (low.includes('callback') || low.includes('later')) return BUTTON_OUTCOMES.callback;
  if (low.includes('not_interested') || low.includes('no_need')) return BUTTON_OUTCOMES.not_interested;
  return null;
}

async function handleButtonReply(fromPhone: string, title: string, id: string, waMessageId: string) {
  const outcome = classifyButton(title, id);
  const last10 = fromPhone.replace(/\D/g, '').slice(-10);

  const { data: contact } = await admin
    .from('acquisition_contacts')
    .select('id, contact_notes, acquisition_status')
    .eq('phone_digits', last10)
    .maybeSingle();

  if (!contact) {
    // No matching acquisition_contacts row (could be an existing customer replying) — just log it.
    return { matched: false, outcome: outcome?.status ?? 'unknown' };
  }
  if (!outcome) {
    return { matched: true, outcome: 'unrecognized_button' };
  }

  const stamp = new Date().toLocaleString('en-IN', { timeZone: 'Asia/Kolkata' });
  const newNote = `[WA Button ${stamp}] ${outcome.note} (msg ${waMessageId})`;
  const combinedNotes = contact.contact_notes ? `${contact.contact_notes}\n${newNote}` : newNote;

  const update: Record<string, unknown> = {
    acquisition_status: outcome.status,
    contact_notes: combinedNotes,
    last_contact_at: new Date().toISOString(),
  };
  if (outcome.optOut) {
    update.opted_out = true;
    update.opted_out_at = new Date().toISOString();
  }

  await admin.from('acquisition_contacts').update(update).eq('id', contact.id);
  return { matched: true, outcome: outcome.status, contact_id: contact.id };
}

Deno.serve(async (req: Request) => {
  const url = new URL(req.url);

  // --- Meta webhook verification (GET) ---
  if (req.method === 'GET') {
    const mode = url.searchParams.get('hub.mode');
    const token = url.searchParams.get('hub.verify_token');
    const challenge = url.searchParams.get('hub.challenge');
    if (mode === 'subscribe' && VERIFY_TOKEN && token === VERIFY_TOKEN) {
      return new Response(challenge ?? '', { status: 200 });
    }
    return new Response('Forbidden', { status: 403 });
  }

  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 });
  }

  let payload: any;
  try {
    payload = await req.json();
  } catch {
    return new Response('Bad Request', { status: 400 });
  }

  const entry = payload?.entry?.[0];
  const change = entry?.changes?.[0];
  const value = change?.value;
  const messages = value?.messages;
  const eventId = entry?.id ? `${entry.id}:${change?.field}:${value?.messages?.[0]?.id ?? crypto.randomUUID()}` : crypto.randomUUID();

  const { data: existing } = await admin
    .from('webhook_events')
    .select('id')
    .eq('event_id', eventId)
    .maybeSingle();
  if (existing) {
    return new Response('OK', { status: 200 });
  }
  const { data: eventRow } = await admin
    .from('webhook_events')
    .insert({ event_id: eventId, payload })
    .select('id')
    .single();

  try {
    if (!messages || messages.length === 0) {
      await admin.from('webhook_events').update({ processed: true, processed_at: new Date().toISOString() }).eq('id', eventRow.id);
      return new Response('OK', { status: 200 });
    }

    const msg = messages[0];
    const fromPhone: string = msg.from;
    const profileName: string | undefined = value?.contacts?.[0]?.profile?.name;

    // --- Interactive quick-reply BUTTON click (e.g. flat_rented_check_mr template) ---
    if (msg.type === 'interactive' && msg.interactive?.type === 'button_reply') {
      const title = msg.interactive.button_reply?.title ?? '';
      const id = msg.interactive.button_reply?.id ?? '';
      const result = await handleButtonReply(fromPhone, title, id, msg.id);
      await admin.from('webhook_events').update({
        processed: true,
        processed_at: new Date().toISOString(),
        result: result as any,
      }).eq('id', eventRow.id);
      return new Response('OK', { status: 200 });
    }
    // Older-style template button payload (type "button")
    if (msg.type === 'button') {
      const title = msg.button?.text ?? '';
      const id = msg.button?.payload ?? '';
      const result = await handleButtonReply(fromPhone, title, id, msg.id);
      await admin.from('webhook_events').update({
        processed: true,
        processed_at: new Date().toISOString(),
        result: result as any,
      }).eq('id', eventRow.id);
      return new Response('OK', { status: 200 });
    }

    const text: string = msg.text?.body ?? '[non-text message]';

    let { data: convo } = await admin
      .from('ai_conversations')
      .select('*')
      .eq('wa_phone', fromPhone)
      .maybeSingle();

    if (!convo) {
      const linkedAcquisition = await admin
        .from('acquisition_contacts')
        .select('id')
        .ilike('phone', `%${fromPhone.slice(-10)}%`)
        .maybeSingle();
      const linkedCustomer = await admin
        .from('customers')
        .select('id')
        .or(`owner_mobile.ilike.%${fromPhone.slice(-10)}%,tenant_mobile.ilike.%${fromPhone.slice(-10)}%`)
        .maybeSingle();

      const insertRes = await admin
        .from('ai_conversations')
        .insert({
          wa_phone: fromPhone,
          wa_profile_name: profileName,
          linked_acquisition_id: linkedAcquisition.data?.id ?? null,
          linked_customer_id: linkedCustomer.data?.id ?? null,
          mode: 'ai',
          last_message_at: new Date().toISOString(),
        })
        .select('*')
        .single();
      convo = insertRes.data;
    } else {
      await admin.from('ai_conversations').update({ last_message_at: new Date().toISOString() }).eq('id', convo.id);
    }

    await admin.from('ai_messages').insert({
      conversation_id: convo.id,
      direction: 'inbound',
      sender: 'customer',
      body: text,
      wa_message_id: msg.id,
      status: 'received',
    });

    const { data: settings } = await admin.from('ai_settings').select('*').eq('id', true).single();
    if (!settings?.ai_enabled || !settings?.auto_reply_enabled || convo.mode !== 'ai') {
      await admin.from('webhook_events').update({ processed: true, processed_at: new Date().toISOString() }).eq('id', eventRow.id);
      return new Response('OK', { status: 200 });
    }

    const handoverWords: string[] = settings.human_handover_keywords ?? HANDOVER_KEYWORDS_FALLBACK;
    const lower = text.toLowerCase();
    if (handoverWords.some((w) => lower.includes(w.toLowerCase()))) {
      await admin.from('ai_conversations').update({ mode: 'human' }).eq('id', convo.id);
      await admin.from('webhook_events').update({ processed: true, processed_at: new Date().toISOString() }).eq('id', eventRow.id);
      return new Response('OK', { status: 200 });
    }

    const since = new Date();
    since.setHours(0, 0, 0, 0);
    const { count: sentToday } = await admin
      .from('ai_messages')
      .select('id', { count: 'exact', head: true })
      .eq('sender', 'ai')
      .gte('created_at', since.toISOString());
    if ((sentToday ?? 0) >= (settings.daily_message_limit ?? 200)) {
      await admin.from('ai_conversations').update({ mode: 'human' }).eq('id', convo.id);
      await admin.from('webhook_events').update({ processed: true, processed_at: new Date().toISOString() }).eq('id', eventRow.id);
      return new Response('OK', { status: 200 });
    }

    let replyText: string | null = null;
    if (ANTHROPIC_API_KEY) {
      replyText = await draftAiReply(text, settings.knowledge_base ?? {});
    }

    if (!replyText) {
      await admin.from('ai_conversations').update({ mode: 'human' }).eq('id', convo.id);
      await admin.from('webhook_events').update({ processed: true, processed_at: new Date().toISOString() }).eq('id', eventRow.id);
      return new Response('OK', { status: 200 });
    }

    if (WA_ACCESS_TOKEN && WA_PHONE_NUMBER_ID) {
      const sendRes = await fetch(`https://graph.facebook.com/v21.0/${WA_PHONE_NUMBER_ID}/messages`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${WA_ACCESS_TOKEN}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          messaging_product: 'whatsapp',
          to: fromPhone,
          text: { body: replyText },
        }),
      });
      const sendJson = await sendRes.json().catch(() => ({}));
      await admin.from('ai_messages').insert({
        conversation_id: convo.id,
        direction: 'outbound',
        sender: 'ai',
        body: replyText,
        wa_message_id: sendJson?.messages?.[0]?.id ?? null,
        status: sendRes.ok ? 'sent' : 'failed',
      });
    }

    await admin.from('webhook_events').update({ processed: true, processed_at: new Date().toISOString() }).eq('id', eventRow.id);
    return new Response('OK', { status: 200 });
  } catch (err) {
    await admin.from('webhook_events').update({ error: String(err) }).eq('id', eventRow.id);
    return new Response('OK', { status: 200 });
  }
});

async function draftAiReply(customerText: string, knowledgeBase: Record<string, unknown>): Promise<string | null> {
  try {
    const systemPrompt = `You are RENTO AI, the WhatsApp assistant for Doorstep Rent Agreement Service, Pune.
Answer only from this approved knowledge base (JSON): ${JSON.stringify(knowledgeBase)}.
Reply in the same language the customer used (Hindi, Marathi, or English) — short, professional, friendly.
Never invent prices, discounts, legal advice, registration guarantees, office hours, or timelines not in the knowledge base.
If you don't know, ask one clarifying question instead of guessing.
You may collect name, locality, and whether this is a new agreement or renewal, and ask for a preferred appointment date/time — but never claim an appointment is confirmed yourself.`;

    const res = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: {
        'x-api-key': ANTHROPIC_API_KEY,
        'anthropic-version': '2023-06-01',
        'content-type': 'application/json',
      },
      body: JSON.stringify({
        model: 'claude-sonnet-5',
        max_tokens: 300,
        system: systemPrompt,
        messages: [{ role: 'user', content: customerText }],
      }),
    });
    if (!res.ok) return null;
    const json = await res.json();
    const text = json?.content?.[0]?.text;
    return typeof text === 'string' && text.trim() ? text.trim() : null;
  } catch {
    return null;
  }
}
