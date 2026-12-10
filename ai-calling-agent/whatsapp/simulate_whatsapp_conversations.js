/**
 * Runs the WhatsApp conversation flow against mock customer replies to
 * prove it works end-to-end — zero cost, zero external account needed.
 * Mirrors the discipline used for the voice-agent simulation: verify by
 * actually running the code, not by describing it.
 */
const { newSession, handleIncomingMessage, TEXT } = require('./conversation_flow');

function runConversation(mobile, replies) {
  console.log(`\n=== Conversation with ${mobile} ===`);
  let session = newSession(mobile);
  console.log('AI:', TEXT.GREETING);
  let result;
  for (const reply of replies) {
    console.log('Customer:', reply);
    result = handleIncomingMessage(session, reply);
    console.log('AI:', result.reply);
    session = result.session;
  }
  if (result && result.crmRecordReady) {
    console.log('--- CRM record (internal only, fee never shown to customer) ---');
    console.log(JSON.stringify(session.crmRecord, null, 2));
  }
  return session;
}

// Scenario 1: genuine interested lead, gives all details
runConversation('9876500001', [
  'Haan',
  '12000',
  '24000',
  '11',
  'Suresh Patil',
  '7 din mein chahiye',
]);

// Scenario 2: customer asks for fee FIRST (before giving any data) — bot
// must redirect to rent, never give a number.
runConversation('9876500002', [
  'Haan',
  'Pehle ye batao kitna charge lagega',
  '12000',
  'Charges kitne honge ye batao pehle', // asks again mid-flow — must redirect to next missing field (deposit)
  '24000',
  '11',
]);

// Scenario 3: owner-reported real case — says "Nahi" then immediately
// asks about charges. Must NOT dead-end; must re-engage and redirect to
// data collection (never just repeat a generic deflect).
runConversation('9876500003', [
  'Nahi',
  'Nai',
  'Kay charges hai',
  '15000',
  '30000',
  '12',
]);

// Scenario 4: genuinely not interested and stays silent/quits (no further message)
runConversation('9876500004', ['Nahi']);

// Scenario 5: owner-reported real case — customer types "CHARGES", then
// unrecognized fee-phrasings ("Fees", "Kitani hai", "Fees kitani hai")
// instead of numbers. Must redirect to the right missing field every
// time, never silently accept gibberish as a valid rent/deposit/tenure
// number and move on.
runConversation('9876500005', [
  'Haan',
  'CHARGES',
  'Fees',
  'Kitani hai',
  'Fees kitani hai',
  '12000',
  '24000',
  '11',
]);

console.log('\nALL WHATSAPP SIMULATION SCENARIOS RAN WITHOUT ERROR');
