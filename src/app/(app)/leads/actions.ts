"use server";

import { createClient } from "@/lib/supabase/server";
import { leadSchema } from "@/lib/validation/lead";
import { revalidatePath } from "next/cache";
import type { LeadStatus } from "@/types/database";

export interface LeadActionResult {
  success?: boolean;
  error?: string;
}

export async function createLeadAction(formData: FormData): Promise<LeadActionResult> {
  const raw = Object.fromEntries(formData.entries());
  const parsed = leadSchema.safeParse(raw);

  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();

  // Find-or-create the customer by mobile, same pattern as Properties.
  let customerId: string;
  const { data: existing } = await supabase
    .from("customers")
    .select("id")
    .eq("mobile", parsed.data.customer_mobile)
    .maybeSingle();

  if (existing) {
    customerId = existing.id;
  } else {
    const { data: created, error: createErr } = await supabase
      .from("customers")
      .insert({
        full_name: parsed.data.customer_name,
        mobile: parsed.data.customer_mobile,
        customer_type: parsed.data.lead_type,
      })
      .select("id")
      .single();
    if (createErr) return { error: "Customer save fail hua: " + createErr.message };
    customerId = created.id;
  }

  const { error } = await supabase.from("leads").insert({
    customer_id: customerId,
    lead_type: parsed.data.lead_type,
    source: parsed.data.source || null,
    status: parsed.data.status as LeadStatus,
    followup_date: parsed.data.followup_date || null,
    remarks: parsed.data.remarks || null,
  });

  if (error) {
    return { error: "Save fail hua: " + error.message };
  }

  revalidatePath("/leads");
  revalidatePath("/dashboard");
  return { success: true };
}

export async function updateLeadStatusAction(leadId: string, status: LeadStatus) {
  const supabase = await createClient();
  const { error } = await supabase.from("leads").update({ status }).eq("id", leadId);
  if (error) return { error: error.message };
  revalidatePath("/leads");
  revalidatePath("/dashboard");
  return { success: true };
}

export async function updateLeadAssignmentAction(leadId: string, staffId: string | null) {
  const supabase = await createClient();
  const { error } = await supabase
    .from("leads")
    .update({ assigned_to: staffId })
    .eq("id", leadId);
  if (error) return { error: error.message };
  revalidatePath("/leads");
  return { success: true };
}
