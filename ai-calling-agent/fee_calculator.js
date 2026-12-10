/**
 * Mirrors computeFeeBreakdown() in mobile-app/lib/business_logic.dart
 * (which is itself documented there as identical to the website's own
 * Fee Calculator / FeeCalculatorScreen in main.dart). DO NOT invent a
 * different formula here — if the Dart source changes, update this file
 * to match it exactly, in the same commit.
 *
 * Verified line-by-line against business_logic.dart on 2026-12-10:
 *   stampDutyBase = totalRent + notionalInterest
 *   stampDuty = round(stampDutyBase * 0.0025)
 *   registrationFee = 1000 (flat, government)
 *   documentHandlingCharges = 300 (flat, government)
 *   governmentTotal = stampDuty + registrationFee + documentHandlingCharges
 *   grandTotal = governmentTotal + round(serviceFee)
 *
 * serviceFee is NEVER hardcoded here — it is the business's own doorstep
 * charge and must always be supplied by the caller (owner-entered per
 * client), exactly as in the Flutter app. If serviceFee is not supplied,
 * this function throws rather than guessing.
 */
function computeFeeBreakdown({ yearlyRents, deposit, serviceFee, monthsPerYear = 11 }) {
  if (!Array.isArray(yearlyRents) || yearlyRents.length === 0) {
    throw new Error('yearlyRents is required (at least one year of rent)');
  }
  if (typeof deposit !== 'number') throw new Error('deposit is required');
  if (typeof serviceFee !== 'number') {
    // Matches the spec's own rule: never guess a service fee.
    throw new Error('serviceFee is required — never guess or default this value');
  }

  let totalRent = 0;
  let totalMonths = 0;
  for (const rent of yearlyRents) {
    totalRent += rent * monthsPerYear;
    totalMonths += monthsPerYear;
  }
  const notionalInterest = deposit * 0.10 * (totalMonths / 12);
  const stampDutyBase = totalRent + notionalInterest;
  const stampDuty = Math.round(stampDutyBase * 0.0025);
  const registrationFee = 1000;
  const documentHandlingCharges = 300;
  const governmentTotal = stampDuty + registrationFee + documentHandlingCharges;
  const roundedServiceFee = Math.round(serviceFee);
  const grandTotal = governmentTotal + roundedServiceFee;

  return {
    stampDuty,
    registrationFee,
    documentHandlingCharges,
    governmentTotal,
    serviceFee: roundedServiceFee,
    grandTotal,
  };
}

module.exports = { computeFeeBreakdown };

// Self-check when run directly: reproduces the spec's own test example
// (rent 10000, deposit 20000, tenure 12 months) and prints the ACTUAL
// verified output, since the spec itself says its "₹2,500" is only a
// placeholder to be checked against the real calculator.
if (require.main === module) {
  const result = computeFeeBreakdown({
    yearlyRents: [10000],
    deposit: 20000,
    serviceFee: 1000, // the app's own prefilled default, for this test only
    monthsPerYear: 12,
  });
  console.log('Verified calculator output for rent=10000, deposit=20000, tenure=12mo, serviceFee=1000:');
  console.log(JSON.stringify(result, null, 2));
}
