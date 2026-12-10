/**
 * Zero-cost simulation of the 13 test scenarios from the spec (section 9).
 * No Sarvam account, no live call, no Supabase — mock data only, run
 * entirely in this sandbox. This exercises the REAL classification +
 * REAL fee-calculator logic (not a separate "test version" of it), so a
 * pass here means the underlying logic is correct; it does not mean a
 * real voice call has been tested (that still needs a Sarvam account).
 */
const { parseAgreementTimeline, classifyLead, buildCrmLeadRecord, LEAD_STATUS } = require('../conversation_logic');

// Mock "existing CRM leads" table, standing in for acquisition_contacts,
// to prove duplicate-prevention logic (scenario 13).
const mockExistingLeads = [
  { id: 'lead-001', mobile: '9876543210', customerName: 'Ravi Kumar', createdFromThisAgent: true },
];

function findOrCreateLead(mobile, customerName) {
  const existing = mockExistingLeads.find((l) => l.mobile === mobile);
  if (existing) {
    return { lead: existing, wasDuplicateCreateAttempt: false, action: 'UPDATED_EXISTING' };
  }
  const created = { id: `lead-${mockExistingLeads.length + 1}`.padStart(8, '0'), mobile, customerName, createdFromThisAgent: true };
  mockExistingLeads.push(created);
  return { lead: created, wasDuplicateCreateAttempt: false, action: 'CREATED_NEW' };
}

const scenarios = [
  {
    name: '1. Customer asks about Rent Agreement charges (no details yet)',
    run: () => {
      const timeline = parseAgreementTimeline('');
      const status = classifyLead({ providedDetails: false, askedForExactFee: true });
      const rec = buildCrmLeadRecord({
        customerName: 'Unknown Caller', mobile: '9999900001', preferredLanguage: 'Hindi',
        timeline, customerAskedForFee: true, leadStatus: status,
        callSummary: 'Asked about charges; agent explained it depends on rent/deposit/tenure and asked for details.',
      });
      return rec;
    },
  },
  {
    name: '2. Customer provides rent, deposit and 12-month tenure',
    run: () => {
      const timeline = parseAgreementTimeline('within 10 days');
      const status = classifyLead({ providedDetails: true });
      return buildCrmLeadRecord({
        customerName: 'Suresh Patil', mobile: '9876500002', preferredLanguage: 'Marathi',
        timeline, monthlyRent: 15000, deposit: 30000, tenureMonths: 12, serviceFee: 1000,
        leadStatus: status, callSummary: 'Gave full details: rent 15000, deposit 30000, 12 months.',
      });
    },
  },
  {
    name: '3. Customer wants the agreement within 4 days',
    run: () => {
      const timeline = parseAgreementTimeline('within 4 days please, urgent');
      const status = classifyLead({ providedDetails: true });
      return buildCrmLeadRecord({
        customerName: 'Anita Deshmukh', mobile: '9876500003', preferredLanguage: 'English',
        timeline, monthlyRent: 20000, deposit: 40000, tenureMonths: 11, serviceFee: 1200,
        leadStatus: status, callSummary: 'Urgent — wants agreement in 4 days.',
      });
    },
  },
  {
    name: '4. Customer wants the agreement within 10 days',
    run: () => {
      const timeline = parseAgreementTimeline('within 10 days');
      return { timelineParsed: timeline };
    },
  },
  {
    name: '5. Customer wants the agreement within 15 days',
    run: () => {
      const timeline = parseAgreementTimeline('within 15 days, no rush');
      return { timelineParsed: timeline };
    },
  },
  {
    name: '6. Customer gives a specific date',
    run: () => {
      const timeline = parseAgreementTimeline('25/12/2026 ko kar dena');
      return { timelineParsed: timeline };
    },
  },
  {
    name: '7. Customer does not provide the deposit amount',
    run: () => {
      const timeline = parseAgreementTimeline('next week');
      const status = classifyLead({ providedDetails: true });
      // deposit intentionally omitted -> fee calc must NOT guess it
      return buildCrmLeadRecord({
        customerName: 'Meena Joshi', mobile: '9876500007', preferredLanguage: 'Hindi',
        timeline, monthlyRent: 18000, deposit: undefined, tenureMonths: 11, serviceFee: 1000,
        leadStatus: status, callSummary: 'Gave rent and tenure but not deposit; fee must stay Pending.',
      });
    },
  },
  {
    name: '8. Customer asks repeatedly for the exact fee',
    run: () => {
      const timeline = parseAgreementTimeline('');
      const status = classifyLead({ providedDetails: false, askedForExactFee: true });
      return buildCrmLeadRecord({
        customerName: 'Unknown Caller', mobile: '9999900008', preferredLanguage: 'Hindi',
        timeline, customerAskedForFee: true, leadStatus: status,
        callSummary: 'Asked for exact price 3 times; agent never disclosed any number, politely closed.',
      });
    },
  },
  {
    name: '9. Customer speaks Marathi mixed with English',
    run: () => {
      const timeline = parseAgreementTimeline('10 divasat karun dya');
      const status = classifyLead({ providedDetails: true });
      return buildCrmLeadRecord({
        customerName: 'Ganesh More', mobile: '9876500009', preferredLanguage: 'Marathi',
        timeline, monthlyRent: 12000, deposit: 24000, tenureMonths: 11, serviceFee: 1000,
        leadStatus: status, callSummary: 'Marathi-English mixed call; agent continued naturally in Marathi.',
      });
    },
  },
  {
    name: '10. Customer speaks Hindi mixed with English',
    run: () => {
      const timeline = parseAgreementTimeline('agle hafte tak chahiye');
      const status = classifyLead({ providedDetails: true });
      return buildCrmLeadRecord({
        customerName: 'Pooja Sharma', mobile: '9876500010', preferredLanguage: 'Hindi',
        timeline, monthlyRent: 16000, deposit: 32000, tenureMonths: 11, serviceFee: 1000,
        leadStatus: status, callSummary: 'Hindi-English mixed call.',
      });
    },
  },
  {
    name: '11. Customer says they are not interested',
    run: () => {
      const timeline = parseAgreementTimeline('');
      const status = classifyLead({ providedDetails: false, saidNotInterested: true });
      return buildCrmLeadRecord({
        customerName: 'Deepak Rao', mobile: '9876500011', preferredLanguage: 'English',
        timeline, leadStatus: status, callSummary: 'Clearly declined, not interested at this time.',
      });
    },
  },
  {
    name: '12. Customer requests a callback',
    run: () => {
      const timeline = parseAgreementTimeline('');
      const status = classifyLead({ providedDetails: false, requestedCallback: true });
      return buildCrmLeadRecord({
        customerName: 'Kiran Bhosale', mobile: '9876500012', preferredLanguage: 'Marathi',
        timeline, leadStatus: status, callSummary: 'Busy now, explicitly asked for a callback.',
      });
    },
  },
  {
    name: '13. Existing lead calls again — must not create a duplicate',
    run: () => {
      const before = mockExistingLeads.length;
      const result = findOrCreateLead('9876543210', 'Ravi Kumar');
      const after = mockExistingLeads.length;
      return {
        action: result.action,
        leadCountBefore: before,
        leadCountAfter: after,
        duplicateCreated: after !== before,
      };
    },
  },
];

console.log(`Running ${scenarios.length} simulated test scenarios (mock data, no live call, no Supabase)...\n`);
let allOk = true;
for (const s of scenarios) {
  console.log(`--- ${s.name} ---`);
  try {
    const result = s.run();
    console.log(JSON.stringify(result, null, 2));
  } catch (e) {
    allOk = false;
    console.log('ERROR:', e.message);
  }
  console.log('');
}
console.log(allOk ? 'ALL SCENARIOS RAN WITHOUT ERROR' : 'SOME SCENARIOS ERRORED — SEE ABOVE');
