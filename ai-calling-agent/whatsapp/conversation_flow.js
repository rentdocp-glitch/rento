/**
 * WhatsApp text conversation state machine for Doorstep Rent Agreement
 * Service — the ZERO-COST way to test whether customers accept an AI
 * assistant before spending anything on voice calling (Sarvam account,
 * DLT/140-series registration, or a paid platform like Vistara AI).
 *
 * Reuses the SAME rules already proven in ../conversation_logic.js and
 * ../fee_calculator.js — timeline parsing, lead classification, CRM
 * record shape, and the fee-disclosure rule. Only the channel is new
 * (WhatsApp text instead of voice); the business logic is identical so
 * this is not a second system to maintain.
 *
 * Pure functions + an in-memory session store — no Supabase, no Meta
 * account, no WhatsApp number needed to prove the conversation works.
 * Run simulate_whatsapp_conversations.js to see it work right now.
 */
const { parseAgreementTimeline, classifyLead, buildCrmLeadRecord, LEAD_STATUS } = require('../conversation_logic');

const STATE = {
  GREETING: 'GREETING',
  ASK_NAME: 'ASK_NAME',
  ASK_RENT: 'ASK_RENT',
  ASK_DEPOSIT: 'ASK_DEPOSIT',
  ASK_TENURE: 'ASK_TENURE',
  ASK_TIMELINE: 'ASK_TIMELINE',
  DONE: 'DONE',
  NOT_INTERESTED: 'NOT_INTERESTED',
};

const TEXT = {
  GREETING:
    'Namaste! Main Doorstep Rent Agreement Service ka AI assistant hoon — Pune mein Rent Agreement banwane mein madad karta hoon (Narhe, Dhayari, Katraj, Sinhagad Road, Baner, Wakad, Hinjewadi, aur aas-paas). Kya aapko Rent Agreement ke liye enquiry karni hai? (Haan/Nahi)',
  ASK_NAME: 'Bahut badhiya! Aapka naam bata dijiye please.',
  ASK_RENT: 'Property ka monthly rent kitna hai (₹ mein)?',
  ASK_DEPOSIT: 'Security deposit kitna hai (₹ mein)?',
  ASK_TENURE: 'Agreement ki tenure kitne mahine ki honi hai? (jaise 11 ya 12 mahine)',
  ASK_TIMELINE:
    'Aapko Agreement kab tak complete chahiye? (jaise "5 din mein", "agle hafte", ya exact date — ye tenant ke shifting date se alag hai, sirf agreement kab chahiye wo batayein)',
  FEE_DEFLECT:
    'Exact charges aapki property ke rent, deposit aur tenure ke hisaab se calculate hote hain — humari team aapko poora, transparent breakdown WhatsApp/call par turant bata degi, koi hidden cost nahi hota. Kya main aapki details note kar loon taaki team aapko exact amount bata sake?',
  NOT_INTERESTED: 'Koi baat nahi! Jab bhi zarurat ho, is number par message kar dijiyega. Dhanyavaad!',
  CLOSING:
    'Shukriya {name}! Aapki details note ho gayi hain — humari team aapko jald hi contact karegi aapke exact charges aur next steps ke saath. Koi aur sawaal ho to yahin poochh sakte hain.',
};

function detectYes(text) {
  return /\b(haan|han|yes|ha|ho|y)\b/i.test(text.trim());
}
function detectNo(text) {
  return /\b(nahi|nhi|no|na)\b/i.test(text.trim());
}
function detectFeeQuestion(text) {
  return /\b(charges?|fee|price|cost|kitna lagega|kharcha|rate)\b/i.test(text);
}
function extractNumber(text) {
  const m = text.replace(/,/g, '').match(/(\d+(?:\.\d+)?)\s*k?/i);
  if (!m) return null;
  let n = parseFloat(m[1]);
  if (/k\b/i.test(text)) n *= 1000;
  return n;
}

/** Creates a fresh session for a new WhatsApp contact (mobile number is the key). */
function newSession(mobile) {
  return {
    mobile,
    state: STATE.GREETING,
    data: {
      customerName: null,
      monthlyRent: null,
      deposit: null,
      tenureMonths: null,
      timeline: null,
      customerAskedForFee: false,
      saidNotInterested: false,
      preferredLanguage: 'Hinglish',
    },
    crmRecord: null, // filled once the conversation reaches DONE
  };
}

/**
 * Advances the conversation by one customer message.
 * Returns { reply, session, crmRecordReady }.
 * Never discloses any amount — mirrors the strict rule in
 * ../config/agent_system_prompt.md.
 */
function handleIncomingMessage(session, incomingText) {
  const text = (incomingText || '').trim();
  const s = { ...session, data: { ...session.data } };

  // Fee question can come at any state — deflect, never disclose, log it.
  if (detectFeeQuestion(text) && s.state !== STATE.GREETING) {
    s.data.customerAskedForFee = true;
    return { reply: TEXT.FEE_DEFLECT, session: s, crmRecordReady: false };
  }

  switch (s.state) {
    case STATE.GREETING: {
      if (detectNo(text)) {
        s.state = STATE.NOT_INTERESTED;
        s.data.saidNotInterested = true;
        return finalize(s, TEXT.NOT_INTERESTED);
      }
      // Treat anything that isn't a clear "no" as interest (greeting is opt-in by nature).
      s.state = STATE.ASK_NAME;
      return { reply: TEXT.ASK_NAME, session: s, crmRecordReady: false };
    }
    case STATE.ASK_NAME: {
      s.data.customerName = text || null;
      s.state = STATE.ASK_RENT;
      return { reply: TEXT.ASK_RENT, session: s, crmRecordReady: false };
    }
    case STATE.ASK_RENT: {
      const rent = extractNumber(text);
      s.data.monthlyRent = rent;
      s.state = STATE.ASK_DEPOSIT;
      return { reply: TEXT.ASK_DEPOSIT, session: s, crmRecordReady: false };
    }
    case STATE.ASK_DEPOSIT: {
      const deposit = extractNumber(text);
      s.data.deposit = deposit;
      s.state = STATE.ASK_TENURE;
      return { reply: TEXT.ASK_TENURE, session: s, crmRecordReady: false };
    }
    case STATE.ASK_TENURE: {
      const tenure = extractNumber(text);
      s.data.tenureMonths = tenure;
      s.state = STATE.ASK_TIMELINE;
      return { reply: TEXT.ASK_TIMELINE, session: s, crmRecordReady: false };
    }
    case STATE.ASK_TIMELINE: {
      s.data.timeline = parseAgreementTimeline(text);
      s.state = STATE.DONE;
      const closingMsg = TEXT.CLOSING.replace('{name}', s.data.customerName || 'Sir/Ma\'am');
      return finalize(s, closingMsg);
    }
    default:
      return { reply: 'Aapka message mil gaya, humari team jald hi aapse contact karegi.', session: s, crmRecordReady: false };
  }
}

function finalize(session, replyText) {
  const leadStatus = classifyLead({
    providedDetails: session.data.monthlyRent != null && session.data.deposit != null,
    askedForExactFee: session.data.customerAskedForFee,
    wantsLater: false,
    saidNotInterested: session.data.saidNotInterested,
    requestedCallback: false,
  });

  const crmRecord = buildCrmLeadRecord({
    customerName: session.data.customerName,
    mobile: session.mobile,
    preferredLanguage: session.data.preferredLanguage,
    timeline: session.data.timeline,
    monthlyRent: session.data.monthlyRent,
    deposit: session.data.deposit,
    tenureMonths: session.data.tenureMonths,
    serviceFee: 1000, // UI default, matches FeeCalculatorScreen's own default; owner can override per-lead in CRM
    customerAskedForFee: session.data.customerAskedForFee,
    leadStatus,
    callSummary: 'WhatsApp AI assistant conversation (text channel, zero-cost pilot)',
  });

  const finalSession = { ...session, crmRecord };
  return { reply: replyText, session: finalSession, crmRecordReady: true };
}

module.exports = { STATE, TEXT, newSession, handleIncomingMessage };
