"use server";

import { createClient } from "@/lib/supabase/server";
import { agreementSchema } from "@/lib/validation/agreement";
import { revalidatePath } from "next/cache";
import type { AgreementStatus } from "@/types/database";

export interface AgreementActionResult {
  success?: boolean;
  error?: string;
}

function addMonths(dateStr: string, months: number): string {
  const d = new Date(dateStr);
  d.setMonth(d.getMonth() + months);
  return d.toISOString().slice(0, 10);
}

async function nextAgreementNumber(
  supabase: Awaited<ReturnType<typeof createClient>>
): Promise<string> {
  const year = new Date().getFullYear();
  const { count } = await supabase
    .from("agreements")
    .select("id", { count: "exact", head: true })
    .gte("created_at", `${year}-01-01`);
  const seq = (count ?? 0) + 1;
  return `DRA-${year}-${String(seq).padStart(4, "0")}`;
}

export async function createAgreementAction(
  formData: FormData
): Promise<AgreementActionResult> {
  const raw = Object.fromEntries(formData.entries());
  const parsed = agreementSchema.safeParse(raw);

  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();
  const { data: property, error: propErr } = await supabase
    .from("properties")
    .select("id, owner_id")
    .eq("id", parsed.data.property_id)
    .maybeSingle();

  if (propErr || !property) {
    return { error: "Property nahi mili." };
  }
  if (!property.owner_id) {
    return { error: "Is property ka owner set nahi hai. Pehle Properties mein owner add karein." };
  }

  // Find-or-create tenant customer by mobile (same pattern as Leads/Properties).
  let tenantId: string;
  const { data: existingTenant } = await supabase
    .from("customers")
    .select("id")
    .eq("mobile", parsed.data.tenant_mobile)
    .maybeSingle();

  if (existingTenant) {
    tenantId = existingTenant.id;
  } else {
    const { data: created, error: createErr } = await supabase
      .from("customers")
      .insert({
        full_name: parsed.data.tenant_name,
        mobile: parsed.data.tenant_mobile,
        customer_type: "tenant",
      })
      .select("id")
      .single();
    if (createErr) return { error: "Tenant save fail hua: " + createErr.message };
    tenantId = created.id;
  }

  const agreementNumber = await nextAgreementNumber(supabase);
  const endDate = addMonths(parsed.data.start_date, parsed.data.duration_months);

  const { data: agreement, error } = await supabase
    .from("agreements")
    .insert({
      agreement_number: agreementNumber,
      property_id: parsed.data.property_id,
      owner_id: property.owner_id,
      tenant_id: tenantId,
      agreement_type: parsed.data.agreement_type || null,
      monthly_rent: parsed.data.monthly_rent,
      security_deposit: parsed.data.security_deposit ?? null,
      duration_months: parsed.data.duration_months,
      start_date: parsed.data.start_date,
      end_date: endDate,
      service_fee: parsed.data.service_fee ?? null,
      status: "New Enquiry",
      notes: parsed.data.notes || null,
    })
    .select("id")
    .single();

  if (error) {
    return { error: "Save fail hua: " + error.message };
  }

  // Keep agreement_parties in sync for future multi-owner/tenant/witness support.
  await supabase.from("agreement_parties").insert([
    { agreement_id: agreement.id, customer_id: property.owner_id, party_role: "owner" },
    { agreement_id: agreement.id, customer_id: tenantId, party_role: "tenant" },
  ]);

  revalidatePath("/agreements");
  revalidatePath("/dashboard");
  return { success: true };
}

export async function updateAgreementStatusAction(agreementId: string, status: AgreementStatus) {
  const supabase = await createClient();
  const { error } = await supabase.from("agreements").update({ status }).eq("id", agreementId);
  if (error) return { error: error.message };
  revalidatePath("/agreements");
  revalidatePath("/dashboard");
  return { success: true };
}
