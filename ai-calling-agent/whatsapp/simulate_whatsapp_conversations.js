/**
 * Runs the WhatsApp conversation flow against mock customer replies to
 * prove it works end-to-end — zero cost, zero external account needed.
 * Mirrors the discipline used for the voice-agent simulation: verify by
 * actually running the code, not by describing it.
 */
const { newSession, handleIncomingMessage } = require('./conversation_flow');

function runConversation(mobile, replies) {
  console.log(`\n=== Conversation with ${mobile} ===`);
  let session = newSession(mobile);
  console.log('AI:', require('./conversation_flow').TEXT.GREETING);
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
  'Suresh Patil',
  '12000',
  '24000',
  '11',
  '7 din mein chahiye',
]);

// Scenario 2: customer repeatedly asks for exact fee before giving details — must never get an amount
runConversation('9876500002', [
  'Haan',
  'Anita',
  'Pehle ye batao kitna charge lagega',
]);

// Scenario 3: not interested right away
runConversation('9876500003', ['Nahi']);

console.log('\nALL WHATSAPP SIMULATION SCENARIOS RAN WITHOUT ERROR');
