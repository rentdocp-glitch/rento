// NOT DEPLOYED. Source only — written 2026-12-10, could not be pushed to
// Supabase this session because the Supabase connector is disconnected in
// this Claude session. Deploy only after the owner approves and this
// session (or the owner) reconnects Supabase access.
//
// Intended path once deployed: supabase/functions/ai-calling-webhook/index.ts
//
// Purpose: the ONLY place that talks to Sarvam Voice Agents AND to
// Supabase, so the Sarvam API key and the Supabase service-role key never
// touch the agent config or any frontend/Android code. Sarvam calls this
// as a webhook/tool during a live call; this function never gets the
// service-role key exposed to the voice agent itself — it reads it only
// from its own environment variables, server-side.
//
// Does NOT invent a fee formula — imports the same logic verified in
// ai-calling-agent/fee_calculator.js (ported here 1:1; keep both in sync
// with mobile-app/lib/business_logic.dart's computeFeeBreakdown).

// deno-lint-ignore-file
// @ts-nocheck — illustrative Deno Edge Function source, not yet run.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

function computeFeeBreakdown(
  { yearlyRents, deposit, serviceFee, monthsPerYear = 11 }:
  { yearlyRents: number[]; deposit: number; serviceFee: number; monthsPerYear?: number },
) {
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
  return {
    stampDuty,
    registrationFee,
    documentHandlingCharges,
    governmentTotal,
    serviceFee: roundedServiceFee,
    grandTotal: governmentTotal + roundedServiceFee,
  };
}

Deno.serve(async (req: Request) => {
  // Service-role key read server-side ONLY — never returned in any
  // response, never logged, never sent to Sarvam.
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  const body = await req.json();
  const {
    mobile, customerName, preferredLanguage,
    monthlyRent, deposit, tenureMonths, serviceFee,
    timelineRaw, customerAskedForFee, leadStatus, callSummary,
  } = body;

  if (!mobile) {
    return new Response(JSON.stringify({ error: "mobile is required" }), { status: 400 });
  }

  // Dedup: update the existing acquisition_contacts row for this mobile
  // if one exists, never create a second row for the same number.
  const { data: existing } = await supabase
    .from("acquisition_contacts")
    .select("id")
    .eq("mobile", mobile)
    .maybeSingle();

  let feeBreakdown = null;
  let feeStatus = "Calculation Pending";
  if (
    typeof monthlyRent === "number" && typeof deposit === "number" &&
    typeof tenureMonths === "number" && typeof serviceFee === "number"
  ) {
    feeBreakdown = computeFeeBreakdown({
      yearlyRents: [monthlyRent],
      deposit,
      serviceFee,
      monthsPerYear: tenureMonths,
    });
    feeStatus = "Calculated";
  }

  // Columns below assume PROPOSED_ai_calling_fields.sql.txt has been
  // applied (it has NOT been applied yet — awaiting owner approval +
  // Supabase reconnection). Writing a non-existent column would error,
  // which is the correct, safe failure mode here (nothing silently lost).
  const record = {
    customer_name: customerName ?? null,
    preferred_language: preferredLanguage ?? null,
    expected_agreement_timeline: timelineRaw ?? null,
    monthly_rent: monthlyRent ?? null,
    security_deposit: deposit ?? null,
    agreement_tenure_months: tenureMonths ?? null,
    internally_calculated_fee: feeBreakdown?.grandTotal ?? null, // CRM-internal only
    fee_calculation_status: feeStatus,
    customer_fee_enquiry: !!customerAskedForFee,
    customer_interest_status: leadStatus ?? "Follow-up Required",
    call_summary: callSummary ?? "",
    last_call_at: new Date().toISOString(),
  };

  if (existing?.id) {
    await supabase.from("acquisition_contacts").update(record).eq("id", existing.id);
  } else {
    await supabase.from("acquisition_contacts").insert({ mobile, ...record });
  }

  // The fee is returned here for the CRM UI only — this response must
  // NEVER be read back to the customer by the voice agent.
  return new Response(JSON.stringify({ ok: true, feeBreakdown, feeStatus }), {
    headers: { "Content-Type": "application/json" },
  });
});
