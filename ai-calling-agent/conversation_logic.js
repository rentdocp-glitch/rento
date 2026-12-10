/**
 * Core business logic for the AI Calling Agent — timeline parsing, lead
 * classification, and CRM record shaping. Pure functions, no Supabase /
 * Sarvam dependency, so they can be unit-tested and simulated right now
 * without any live account or paid service.
 *
 * Reuses computeFeeBreakdown from fee_calculator.js — never a separate
 * fee formula.
 */
const { computeFeeBreakdown } = require('./fee_calculator');

/**
 * Parses what the customer said about WHEN they want the Rent Agreement
 * completed (never the tenant's shifting date — the spec is explicit
 * these are different things and must not be confused).
 *
 * Returns { kind: 'approximate_days'|'exact_date'|'relative'|'unknown', ...}
 * Never invents a calendar date from a vague answer like "within 10 days".
 */
function parseAgreementTimeline(customerText) {
  if (!customerText || !customerText.trim()) {
    return { kind: 'unknown', raw: customerText ?? null };
  }
  const text = customerText.trim();
  const lower = text.toLowerCase();

  // "within N days" / "N din mein" / "N divasat"
  const withinDaysMatch = lower.match(/(?:within|in)\s*(\d{1,3})\s*day/) ||
    lower.match(/(\d{1,3})\s*(?:din|divas)/);
  if (withinDaysMatch) {
    const days = parseInt(withinDaysMatch[1], 10);
    return { kind: 'approximate_days', days, raw: text, label: `within ${days} days` };
  }

  // "next week"
  if (/next week|agle hafte|pudhchya aathavdyat/.test(lower)) {
    return { kind: 'relative', label: 'next week', raw: text };
  }

  // exact date formats: DD/MM, DD-MM, "15 December", "15 Dec 2026"
  const exactDateMatch =
    text.match(/\b(\d{1,2})[\/\-](\d{1,2})(?:[\/\-](\d{2,4}))?\b/) ||
    text.match(/\b(\d{1,2})\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s*(\d{2,4})?\b/i);
  if (exactDateMatch) {
    return { kind: 'exact_date', raw: text, label: text };
  }

  // If the customer explicitly says they don't know / don't want to share,
  // that's a valid, non-forced answer per the spec — not "unknown-blocking".
  if (/don'?t know|not sure|pata nahi|mahit nahi|abhi tay nahi/.test(lower)) {
    return { kind: 'declined', raw: text };
  }

  // Fallback: keep the customer's own words rather than guessing a bucket.
  return { kind: 'unparsed_keep_verbatim', raw: text, label: text };
}

/**
 * Classifies the lead from the conversation outcome. Never defaults to
 * "Interested" — only genuine signals produce that label.
 */
const LEAD_STATUS = {
  INTERESTED: 'Interested',
  FEE_ENQUIRY: 'Fee Enquiry',
  FOLLOW_UP_REQUIRED: 'Follow-up Required',
  NOT_INTERESTED: 'Not Interested',
  CALLBACK_REQUESTED: 'Callback Requested',
};

function classifyLead({ providedDetails, askedForExactFee, wantsLater, saidNotInterested, requestedCallback }) {
  if (saidNotInterested) return LEAD_STATUS.NOT_INTERESTED;
  if (requestedCallback) return LEAD_STATUS.CALLBACK_REQUESTED;
  if (wantsLater) return LEAD_STATUS.FOLLOW_UP_REQUIRED;
  if (askedForExactFee && !providedDetails) return LEAD_STATUS.FEE_ENQUIRY;
  if (providedDetails) return LEAD_STATUS.INTERESTED;
  return LEAD_STATUS.FOLLOW_UP_REQUIRED; // safest default: never silently drop a lead
}

/**
 * Builds the CRM lead record exactly in the field order/shape the spec
 * requires, with the calculated fee NEVER meant for customer display —
 * callers must keep this object server-side / CRM-only.
 */
function buildCrmLeadRecord({
  customerName,
  mobile,
  preferredLanguage,
  timeline, // output of parseAgreementTimeline()
  monthlyRent,
  deposit,
  tenureMonths,
  serviceFee,
  customerAskedForFee,
  leadStatus,
  callSummary,
}) {
  let feeResult = null;
  let feeStatus = 'Calculation Pending';

  const haveAllInputs =
    typeof monthlyRent === 'number' &&
    typeof deposit === 'number' &&
    typeof tenureMonths === 'number' &&
    typeof serviceFee === 'number';

  if (haveAllInputs) {
    try {
      feeResult = computeFeeBreakdown({
        yearlyRents: [monthlyRent],
        deposit,
        serviceFee,
        monthsPerYear: tenureMonths,
      });
      feeStatus = 'Calculated';
    } catch (e) {
      feeStatus = 'Calculation Pending';
    }
  }

  const timelineLabel = timeline?.label || timeline?.raw || 'Not shared';

  return {
    // This is WHEN THE CUSTOMER WANTS TO START the agreement process, not a
    // completion deadline. Readiness after that is NOT a fixed number of
    // days — once submitted, it goes to the government portal for
    // approval, and how long that takes depends on the portal's own
    // processing load/speed at that time, which varies. Never state a
    // fixed turnaround (e.g. "2-3 days") to the customer or in the CRM as
    // a promise. Also distinct from the tenant's shifting date.
    topPriorityNote: leadStatus === LEAD_STATUS.INTERESTED || leadStatus === LEAD_STATUS.FOLLOW_UP_REQUIRED
      ? `WANTS TO START AGREEMENT: ${timelineLabel.toUpperCase()} (READY TIME DEPENDS ON GOVT PORTAL APPROVAL SPEED AT SUBMISSION TIME — NOT FIXED)`
      : `${leadStatus.toUpperCase()}`,
    customerName: customerName ?? null,
    mobile: mobile ?? null,
    preferredLanguage: preferredLanguage ?? null,
    expectedAgreementStartTimeline: timelineLabel,
    monthlyRent: monthlyRent ?? null,
    securityDeposit: deposit ?? null,
    agreementTenureMonths: tenureMonths ?? null,
    internallyCalculatedFee: feeResult ? feeResult.grandTotal : null, // CRM-internal only, never spoken to customer
    feeCalculationStatus: feeStatus,
    customerFeeEnquiry: !!customerAskedForFee,
    customerInterestStatus: leadStatus,
    callSummary: callSummary ?? '',
    ownerFollowUpRequired: leadStatus !== LEAD_STATUS.NOT_INTERESTED,
    _internalFeeBreakdown: feeResult, // full breakdown, CRM-internal only
  };
}

module.exports = { parseAgreementTimeline, classifyLead, buildCrmLeadRecord, LEAD_STATUS };
