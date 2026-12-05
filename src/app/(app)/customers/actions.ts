"use server";

import { createClient } from "@/lib/supabase/server";
import { customerSchema } from "@/lib/validation/customer";
import { revalidatePath } from "next/cache";

export interface ActionResult {
  success?: boolean;
  error?: string;
  duplicate?: { id: string; full_name: string } | null;
}

export async function createCustomerAction(formData: FormData): Promise<ActionResult> {
  const raw = Object.fromEntries(formData.entries());
  const parsed = customerSchema.safeParse(raw);

  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();

  // Duplicate-mobile detection (non-blocking: caller decides whether to force-create).
  const forceCreate = raw.force_create === "true";
  if (!forceCreate) {
    const { data: existing } = await supabase
      .from("customers")
      .select("id, full_name")
      .eq("mobile", parsed.data.mobile)
      .is("archived_at", null)
      .maybeSingle();

    if (existing) {
      return { duplicate: existing };
    }
  }

  const { error } = await supabase.from("customers").insert({
    full_name: parsed.data.full_name,
    mobile: parsed.data.mobile,
    alternate_mobile: parsed.data.alternate_mobile || null,
    email: parsed.data.email || null,
    customer_type: parsed.data.customer_type,
    locality: parsed.data.locality || null,
    address: parsed.data.address || null,
    notes: parsed.data.notes || null,
  });

  if (error) {
    return { error: "Save fail hua: " + error.message };
  }

  revalidatePath("/customers");
  return { success: true };
}

export async function updateCustomerAction(
  customerId: string,
  formData: FormData
): Promise<ActionResult> {
  const raw = Object.fromEntries(formData.entries());
  const parsed = customerSchema.safeParse(raw);

  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();

  // Duplicate-mobile check, excluding this customer itself.
  const forceCreate = raw.force_create === "true";
  if (!forceCreate) {
    const { data: existing } = await supabase
      .from("customers")
      .select("id, full_name")
      .eq("mobile", parsed.data.mobile)
      .neq("id", customerId)
      .is("archived_at", null)
      .maybeSingle();

    if (existing) {
      return { duplicate: existing };
    }
  }

  const { error } = await supabase
    .from("customers")
    .update({
      full_name: parsed.data.full_name,
      mobile: parsed.data.mobile,
      alternate_mobile: parsed.data.alternate_mobile || null,
      email: parsed.data.email || null,
      customer_type: parsed.data.customer_type,
      locality: parsed.data.locality || null,
      address: parsed.data.address || null,
      notes: parsed.data.notes || null,
    })
    .eq("id", customerId);

  if (error) {
    return { error: "Update fail hua: " + error.message };
  }

  revalidatePath("/customers");
  revalidatePath(`/customers/${customerId}`);
  return { success: true };
}
