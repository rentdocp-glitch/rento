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

export interface BulkLeadRow {
  customer_name: string;
  customer_mobile: string;
  lead_type: string;
  source?: string;
  followup_date?: string;
  remarks?: string;
}

export interface BulkLeadResult {
  added: number;
  skipped: number;
  errors: string[];
}

export async function bulkCreateLeadsAction(rows: BulkLeadRow[]): Promise<BulkLeadResult> {
  const result: BulkLeadResult = { added: 0, skipped: 0, errors: [] };

  if (!rows || rows.length === 0) {
    return { added: 0, skipped: 0, errors: ["Koi row nahi mili. Pehle data paste ya upload karein."] };
  }
  if (rows.length > 500) {
    return { added: 0, skipped: 0, errors: ["Ek baar mein 500 se zyada leads upload na karein. List ko chhote parts mein baantein."] };
  }

  const supabase = await createClient();

  for (let i = 0; i < rows.length; i++) {
    const rowNum = i + 1;
    const parsed = leadSchema.safeParse({
      customer_name: rows[i].customer_name,
      customer_mobile: rows[i].customer_mobile,
      lead_type: (rows[i].lead_type || "tenant").toLowerCase(),
      source: rows[i].source || "",
      followup_date: rows[i].followup_date || "",
      remarks: rows[i].remarks || "",
    });

    if (!parsed.success) {
      result.skipped++;
      result.errors.push(`Row ${rowNum}: ${parsed.error.issues[0]?.message || "data galat hai"}`);
      continue;
    }

    try {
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
        if (createErr || !created) {
          result.skipped++;
          result.errors.push(`Row ${rowNum} (${parsed.data.customer_mobile}): ${createErr?.message || "customer save fail"}`);
          continue;
        }
        customerId = created.id;
      }

      const { error: leadErr } = await supabase.from("leads").insert({
        customer_id: customerId,
        lead_type: parsed.data.lead_type,
        source: parsed.data.source || "Bulk Upload",
        status: "New" as LeadStatus,
        followup_date: parsed.data.followup_date || null,
        remarks: parsed.data.remarks || null,
      });

      if (leadErr) {
        result.skipped++;
        result.errors.push(`Row ${rowNum} (${parsed.data.customer_mobile}): ${leadErr.message}`);
        continue;
      }

      result.added++;
    } catch (e) {
      result.skipped++;
      result.errors.push(`Row ${rowNum}: ${e instanceof Error ? e.message : "unexpected error"}`);
    }
  }

  revalidatePath("/leads");
  revalidatePath("/dashboard");
  return result;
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
