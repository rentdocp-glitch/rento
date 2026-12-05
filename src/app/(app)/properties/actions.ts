"use server";

import { createClient } from "@/lib/supabase/server";
import { propertySchema } from "@/lib/validation/property";
import { revalidatePath } from "next/cache";

export interface PropertyActionResult {
  success?: boolean;
  error?: string;
}

export async function createPropertyAction(formData: FormData): Promise<PropertyActionResult> {
  const raw = Object.fromEntries(formData.entries());
  const parsed = propertySchema.safeParse(raw);

  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();

  let ownerId: string | null = null;
  if (parsed.data.owner_mobile) {
    const { data: owner } = await supabase
      .from("customers")
      .select("id")
      .eq("mobile", parsed.data.owner_mobile)
      .maybeSingle();

    if (owner) {
      ownerId = owner.id;
    } else {
      // No matching owner yet — create a bare-bones owner record so the
      // property isn't orphaned; staff can fill in the rest later from
      // the Customers page.
      const { data: created, error: createErr } = await supabase
        .from("customers")
        .insert({
          full_name: "Owner (" + parsed.data.owner_mobile + ")",
          mobile: parsed.data.owner_mobile,
          customer_type: "owner",
        })
        .select("id")
        .single();
      if (createErr) return { error: "Owner save fail hua: " + createErr.message };
      ownerId = created.id;
    }
  }

  const { error } = await supabase.from("properties").insert({
    owner_id: ownerId,
    property_type: parsed.data.property_type || null,
    flat_number: parsed.data.flat_number || null,
    society_name: parsed.data.society_name,
    locality: parsed.data.locality,
    full_address: parsed.data.full_address || null,
    city: parsed.data.city || "Pune",
    pincode: parsed.data.pincode || null,
    monthly_rent: parsed.data.monthly_rent || null,
    deposit: parsed.data.deposit || null,
    furnishing_status: parsed.data.furnishing_status || null,
    property_status: parsed.data.property_status || "available",
  });

  if (error) {
    return { error: "Save fail hua: " + error.message };
  }

  revalidatePath("/properties");
  return { success: true };
}

export async function updatePropertyAction(
  propertyId: string,
  formData: FormData
): Promise<PropertyActionResult> {
  const raw = Object.fromEntries(formData.entries());
  const parsed = propertySchema.safeParse(raw);

  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();

  let ownerId: string | null = null;
  if (parsed.data.owner_mobile) {
    const { data: owner } = await supabase
      .from("customers")
      .select("id")
      .eq("mobile", parsed.data.owner_mobile)
      .maybeSingle();

    if (owner) {
      ownerId = owner.id;
    } else {
      const { data: created, error: createErr } = await supabase
        .from("customers")
        .insert({
          full_name: "Owner (" + parsed.data.owner_mobile + ")",
          mobile: parsed.data.owner_mobile,
          customer_type: "owner",
        })
        .select("id")
        .single();
      if (createErr) return { error: "Owner save fail hua: " + createErr.message };
      ownerId = created.id;
    }
  }

  const { error } = await supabase
    .from("properties")
    .update({
      owner_id: ownerId,
      property_type: parsed.data.property_type || null,
      flat_number: parsed.data.flat_number || null,
      society_name: parsed.data.society_name,
      locality: parsed.data.locality,
      full_address: parsed.data.full_address || null,
      city: parsed.data.city || "Pune",
      pincode: parsed.data.pincode || null,
      monthly_rent: parsed.data.monthly_rent || null,
      deposit: parsed.data.deposit || null,
      furnishing_status: parsed.data.furnishing_status || null,
      property_status: parsed.data.property_status || "available",
    })
    .eq("id", propertyId);

  if (error) {
    return { error: "Update fail hua: " + error.message };
  }

  revalidatePath("/properties");
  return { success: true };
}
