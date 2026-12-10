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
 * v2 (owner feedback after testing demo_chat.html): when the customer
 * asks about fees, do NOT just deflect with "team will tell you" — that
 * dead-ends the conversation. Instead, explain that charges depend on
 * rent/deposit/tenure and immediately ask for whichever of those is
 * still missing, same as a human sales call would. If all three are
 * already known, say the team will share the breakdown and keep
 * collecting whatever's left (name/timeline) — the amount itself is
 * still never disclosed, only the ask changes from "note your details"
 * to "give me the one piece I actually need".
 * A message after "Not Interested" is treated as re-engagement, not a
 * dead end, since the demo showed a customer asking about fees right
 * after saying "Nahi" — that's someone still interested.
 *
 * Field order is RENT -> DEPOSIT -> TENURE -> NAME -> TIMELINE, because
 * those first three are exactly what a fee question needs answered.
 */
const { parseAgreementTimeline, classifyLead, buildCrmLeadRecord, LEAD_STATUS } = require('../conversation_logic');

const STATE = {
  GREETING: 'GREETING',
  ASK_RENT: 'ASK_RENT',
  ASK_DEPOSIT: 'ASK_DEPOSIT',
  ASK_TENURE: 'ASK_TENURE',
  ASK_NAME: 'ASK_NAME',
  ASK_TIMELINE: 'ASK_TIMELINE',
  DONE: 'DONE',
  NOT_INTERESTED: 'NOT_INTERESTED',
};

const TEXT = {
  GREETING:
    'Namaste! Main Doorstep Rent Agreement Service ka AI assistant hoon — Pune mein Rent Agreement banwane mein madad karta hoon (Narhe, Dhayari, Katraj, Sinhagad Road, Baner, Wakad, Hinjewadi, aur aas-paas). Kya aapko Rent Agreement ke liye enquiry karni hai? (Haan/Nahi)',
  ASK_RENT: 'Property ka monthly rent kitna hai (₹ mein)?',
  ASK_DEPOSIT: 'Security deposit kitna hai (₹ mein)?',
  ASK_TENURE: 'Agreement ki tenure kitne mahine ki honi hai? (jaise 11 ya 12 mahine)',
  ASK_NAME: 'Aapka naam bata dijiye please.',
  ASK_TIMELINE:
    'Aap Agreement kab banwana chahte hain? (jaise "aaj", "kal", koi exact date, ya "1-2 din mein") — ye tenant ke shifting date se alag hai, sirf agreement banwane ka time batayein.',
  FEE_DEPENDS_ON:
    'Charges aapke property ke monthly rent, security deposit aur agreement tenure ke hisaab se alag-alag calculate hote hain, isliye pehle ye details chahiye hongi.',
  FEE_ALL_SET:
    'Aapki rent/deposit/tenure details note ho chuki hain — humari team aapko exact charges ka poora, transparent breakdown turant bata degi, koi hidden cost nahi hota.',
  NOT_INTERESTED: 'Koi baat nahi! Jab bhi zarurat ho, is number par message kar dijiyega. Dhanyavaad!',
  RE_ENGAGE: 'Theek hai, chaliye phir se shuru karte hain!',
  NUMBER_NOT_UNDERSTOOD: 'Mujhe sirf amount number mein chahiye (jaise "12000" ya "12k").',
  CLOSING:
    'Shukriya {name}! Aapki details note ho gayi hain. Agreement banne ke baad ise government portal par approval ke liye submit kiya jata hai — us samay portal ki processing speed ke hisaab se ready hone mein time lagta hai, isliye exact ready-date submit karne ke baad hi confirm hoga. Humari team aapko jald hi contact karegi exact charges aur next steps ke saath. Koi aur sawaal ho to yahin poochh sakte hain.',
};

function detectNo(text) {
  return /\b(nahi|nhi|no|na)\b/i.test(text.trim());
}
function detectFeeQuestion(text) {
  // Broad on purpose: real customers write "fees", "Kitani hai", "Fees
  // kitani hai", "kitna hoga" etc, not the textbook phrasing — a narrow
  // regex was silently missing these and letting them fall through as if
  // they were valid numeric answers (see extractNumber callers below).
  return /\b(charges?|fees?|price|cost|kharcha|rate|paisa|amount|total)\b/i.test(text) ||
    /\bkit\w*n\w*\b/i.test(text); // catches kitna/kitni/kitne/kitana/kitani, any spelling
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
    crmRecord: null, // filled once the conversation reaches DONE / NOT_INTERESTED
  };
}

/**
 * Decides what to say/ask next when the customer brings up fees — never
 * a dead end, always moves the conversation toward whichever of
 * rent/deposit/tenure is still missing (exactly what a human would ask).
 */
function handleFeeQuestion(data) {
  if (data.monthlyRent == null) return { reply: `${TEXT.FEE_DEPENDS_ON} ${TEXT.ASK_RENT}`, nextState: STATE.ASK_RENT };
  if (data.deposit == null) return { reply: `${TEXT.FEE_DEPENDS_ON} ${TEXT.ASK_DEPOSIT}`, nextState: STATE.ASK_DEPOSIT };
  if (data.tenureMonths == null) return { reply: `${TEXT.FEE_DEPENDS_ON} ${TEXT.ASK_TENURE}`, nextState: STATE.ASK_TENURE };
  // All 3 fee-inputs known — never disclose the number, just keep closing the lead.
  if (data.customerName == null) return { reply: `${TEXT.FEE_ALL_SET} ${TEXT.ASK_NAME}`, nextState: STATE.ASK_NAME };
  if (data.timeline == null) return { reply: `${TEXT.FEE_ALL_SET} ${TEXT.ASK_TIMELINE}`, nextState: STATE.ASK_TIMELINE };
  return { reply: TEXT.FEE_ALL_SET, nextState: STATE.DONE };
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

  // A message after "Not Interested" is re-engagement, not a dead end —
  // reset and treat this message as if it just arrived at GREETING.
  const isReEngaging = s.state === STATE.NOT_INTERESTED && !detectNo(text);
  if (isReEngaging) {
    s.state = STATE.GREETING;
    s.data.saidNotInterested = false;
  }

  // Fee question can come at any live state — redirect toward whichever
  // rent/deposit/tenure field is still missing instead of dead-ending.
  if (detectFeeQuestion(text) && s.state !== STATE.NOT_INTERESTED) {
    s.data.customerAskedForFee = true;
    const { reply, nextState } = handleFeeQuestion(s.data);
    s.state = nextState;
    if (nextState === STATE.DONE) {
      return finalize(s, reply);
    }
    return { reply: (isReEngaging ? `${TEXT.RE_ENGAGE} ` : '') + reply, session: s, crmRecordReady: false };
  }

  switch (s.state) {
    case STATE.GREETING: {
      if (detectNo(text)) {
        s.state = STATE.NOT_INTERESTED;
        s.data.saidNotInterested = true;
        return finalize(s, TEXT.NOT_INTERESTED);
      }
      s.state = STATE.ASK_RENT;
      return { reply: TEXT.ASK_RENT, session: s, crmRecordReady: false };
    }
    case STATE.ASK_RENT: {
      const rent = extractNumber(text);
      if (rent == null) {
        return { reply: `${TEXT.NUMBER_NOT_UNDERSTOOD} ${TEXT.ASK_RENT}`, session: s, crmRecordReady: false };
      }
      s.data.monthlyRent = rent;
      s.state = STATE.ASK_DEPOSIT;
      return { reply: TEXT.ASK_DEPOSIT, session: s, crmRecordReady: false };
    }
    case STATE.ASK_DEPOSIT: {
      const deposit = extractNumber(text);
      if (deposit == null) {
        return { reply: `${TEXT.NUMBER_NOT_UNDERSTOOD} ${TEXT.ASK_DEPOSIT}`, session: s, crmRecordReady: false };
      }
      s.data.deposit = deposit;
      s.state = STATE.ASK_TENURE;
      return { reply: TEXT.ASK_TENURE, session: s, crmRecordReady: false };
    }
    case STATE.ASK_TENURE: {
      const tenure = extractNumber(text);
      if (tenure == null) {
        return { reply: `${TEXT.NUMBER_NOT_UNDERSTOOD} ${TEXT.ASK_TENURE}`, session: s, crmRecordReady: false };
      }
      s.data.tenureMonths = tenure;
      s.state = STATE.ASK_NAME;
      return { reply: TEXT.ASK_NAME, session: s, crmRecordReady: false };
    }
    case STATE.ASK_NAME: {
      s.data.customerName = text || null;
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
