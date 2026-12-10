# WhatsApp AI Assistant — Owner's Steps to Go Live (Zero Cost)

This is the **free, zero-DLT alternative** to voice calling, to test whether
customers accept an AI assistant before spending on Sarvam / DLT registration
/ any paid calling platform (Vistara AI, etc.).

## What's already built and verified (no action needed from you)
- `conversation_flow.js` — the full conversation logic (greeting → name →
  rent → deposit → tenure → agreement timeline → closing), reusing the
  exact same fee calculator and never disclosing any amount to the
  customer, with lead classification and CRM record shaping.
- `simulate_whatsapp_conversations.js` — actually run, output verified:
  3 scenarios (interested lead, repeated fee question, not-interested) all
  passed with no amount ever shown to the customer.
- `demo_chat.html` — a standalone, zero-backend demo you can open right
  now in any browser (phone or laptop) and try the conversation yourself.
  Nothing here talks to WhatsApp or any server — it's purely to let you
  see and feel the conversation quality before connecting it to real
  WhatsApp.

## What only you can do (account creation — Claude cannot do this)

To connect this logic to your **real** WhatsApp number so it replies to
real customers automatically, you need a free Meta WhatsApp Cloud API
account. This needs your own business verification — the same reason
Claude could not create your DLT/Jio account.

1. Go to **business.facebook.com** and create (or use your existing)
   Meta Business Manager account for "Doorstep Rent Agreement Service".
2. Go to **developers.facebook.com** → create an App → add the
   "WhatsApp" product.
3. In the WhatsApp dashboard, Meta gives you a **free test phone number**
   immediately (no cost) to try sending/receiving messages — good enough
   to pilot the AI assistant before moving to your own number.
4. To use your actual business number (93562 21329) instead of the test
   number, you'll need to verify it with Meta (OTP to that number) — do
   this yourself, same rule as any OTP/password step.
5. Note down the **Phone Number ID**, **Permanent Access Token**, and set
   a **Verify Token** of your choice (any random string) — these three
   values go into Supabase as secrets once you're ready to deploy.
6. First 1,000 service conversations per month are free on WhatsApp
   Cloud API — more than enough for a pilot at your current enquiry
   volume.

Once you have these three values, tell me and I will:
- Deploy `whatsapp-webhook.ts` (fully ported from `conversation_flow.js`)
  as a Supabase Edge Function.
- Register it as your webhook URL in the Meta dashboard (you'll need to
  paste the URL there yourself, since that's inside your own Meta
  account).
- Test it end-to-end with a real WhatsApp message.

## In the meantime
Open `demo_chat.html` and try a few conversations yourself (or show it
to a couple of trusted customers/friends) to judge conversation quality
and decide if this feels right for Doorstep Rent Agreement Service's
customers — completely free, no setup needed.
