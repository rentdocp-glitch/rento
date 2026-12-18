"use server";

import { createClient } from "@/lib/supabase/server";
import { acquisitionContactSchema } from "@/lib/validation/acquisition";
import { revalidatePath } from "next/cache";

// One row as parsed from a pasted/uploaded sheet — all strings, same shape
// as the Flutter app's bulk-import screen (_acqImportFields), in this exact
// column order so a sheet built for one app works unchanged in the other:
// owner_name, phone, property_type, society_name, flat_no, floor, road,
// property_description, locality, pincode, bhk, sqft, price_text, remarks
export interface BulkAcquisitionRow {
  owner_name?: string;
  phone: string;
  property_type?: string;
  society_name?: string;
  flat_no?: string;
  floor?: string;
  road?: string;
  property_description?: string;
  locality?: string;
  pincode?: string;
  bhk?: string;
  sqft?: string;
  price_text?: string;
  remarks?: string;
}

export interface BulkAcquisitionResult {
  added: number;
  skipped: number;
  errors: string[];
}

export async function bulkCreateAcquisitionContactsAction(
  rows: BulkAcquisitionRow[]
): Promise<BulkAcquisitionResult> {
  const result: BulkAcquisitionResult = { added: 0, skipped: 0, errors: [] };

  if (!rows || rows.length === 0) {
    return { added: 0, skipped: 0, errors: ["Koi row nahi mili. Pehle data paste ya upload karein."] };
  }
  if (rows.length > 500) {
    return {
      added: 0,
      skipped: 0,
      errors: ["Ek baar mein 500 se zyada contacts upload na karein. List ko chhote parts mein baantein."],
    };
  }

  const supabase = await createClient();

  // Dedupe against the whole table once up front (cheap: phone column is
  // indexed) rather than one query per row.
  const { data: existingRows, error: existingErr } = await supabase
    .from("acquisition_contacts")
    .select("phone");
  if (existingErr) {
    return { added: 0, skipped: 0, errors: ["Existing data check fail hua: " + existingErr.message] };
  }
  const existingPhones = new Set((existingRows || []).map((r) => (r.phone || "").replace(/\D/g, "").slice(-10)));
  const seenInBatch = new Set<string>();

  const toInsert: BulkAcquisitionRow[] = [];
  for (let i = 0; i < rows.length; i++) {
    const rowNum = i + 1;
    const parsed = acquisitionContactSchema.safeParse(rows[i]);
    if (!parsed.success) {
      result.skipped++;
      result.errors.push(`Row ${rowNum}: ${parsed.error.issues[0]?.message || "data galat hai"}`);
      continue;
    }
    const phone10 = parsed.data.phone;
    if (existingPhones.has(phone10) || seenInBatch.has(phone10)) {
      result.skipped++;
      result.errors.push(`Row ${rowNum} (${phone10}): pehle se maujood hai (duplicate)`);
      continue;
    }
    seenInBatch.add(phone10);
    toInsert.push({ ...rows[i], phone: phone10 });
  }

  if (toInsert.length === 0) {
    result.errors.unshift("Koi nayi valid row nahi mili — sab duplicate ya invalid hain.");
    return result;
  }

  const batchLabel = `web-upload-${new Date().toISOString().slice(0, 10)}`;
  const payload = toInsert.map((r) => ({
    owner_name: r.owner_name?.trim() || null,
    phone: r.phone,
    property_type: r.property_type?.trim() || "Residential",
    society_name: r.society_name?.trim() || null,
    flat_no: r.flat_no?.trim() || null,
    floor: r.floor?.trim() || null,
    road: r.road?.trim() || null,
    property_description: r.property_description?.trim() || null,
    locality: r.locality?.trim() || null,
    pincode: r.pincode?.trim() || null,
    bhk: r.bhk?.trim() || null,
    sqft: r.sqft?.trim() || null,
    price_text: r.price_text?.trim() || null,
    remarks: r.remarks?.trim() || null,
    import_batch: batchLabel,
    import_source: "web_bulk_upload",
    // Starts as 'Daily Data' (not 'New Data') — matches the mobile app's
    // 5-day Daily Data -> New Data auto-promotion, so a web-uploaded
    // contact behaves identically to one uploaded from the phone.
    acquisition_status: "Daily Data" as const,
    consent_status: "unknown" as const,
  }));

  const { error: insertErr, count } = await supabase
    .from("acquisition_contacts")
    .insert(payload, { count: "exact" });

  if (insertErr) {
    // 18 Dec 2026: acquisition_contacts.phone_digits now has a DB-level
    // unique constraint (owner found 40 numbers duplicated 3x each, risking
    // repeat WhatsApp sends to the same person). The dedup check above
    // already catches almost everything, but a number added from another
    // device in the same moment can still race past it — show a clear
    // message in that rare case instead of the raw Postgres error. The
    // whole batch insert is atomic: nothing from this batch was added.
    if (insertErr.message.includes("acquisition_contacts_phone_digits_unique") || insertErr.message.includes("duplicate key")) {
      result.errors.push(
        "Is batch mein koi number already CRM mein aa chuka hai (shaayad kisi aur device se, isi waqt) — poora batch cancel ho gaya, kuch insert nahi hua. Dobara upload try karein."
      );
    } else {
      result.errors.push("Insert fail hua: " + insertErr.message);
    }
    return result;
  }

  result.added = count ?? toInsert.length;

  revalidatePath("/acquisition");
  revalidatePath("/dashboard");
  return result;
}

export interface SendTemplateDetail {
  id: string;
  status: "sent" | "failed" | "skipped";
  reason?: string;
}

export interface SendTemplateResult {
  sent: number;
  failed: number;
  skipped: number;
  details: SendTemplateDetail[];
  error?: string;
}

// Triggers an approved WhatsApp template (WABA "Easy Deals", number
// 9637377179) for the given acquisition_contacts rows, via the
// whatsapp-send-template Edge Function. Returns 503 (as `error`) until the
// owner adds the WHATSAPP_TEMPLATE_ACCESS_TOKEN / WHATSAPP_TEMPLATE_PHONE_NUMBER_ID
// secrets in Supabase — see that function's own header comment.
//
// `template` lets the caller pick which approved template to send (18 Dec
// 2026: web UI got the same template dropdown the mobile app already had) —
// the Edge Function's own ALLOWED_TEMPLATES list is the source of truth for
// which names are valid; omit it to keep the original flat_rented_check_mr
// default.
export async function sendWhatsappTemplateAction(
  contactIds: string[],
  template?: string
): Promise<SendTemplateResult> {
  if (!contactIds || contactIds.length === 0) {
    return { sent: 0, failed: 0, skipped: 0, details: [], error: "Koi contact select nahi kiya gaya." };
  }
  if (contactIds.length > 50) {
    return {
      sent: 0,
      failed: 0,
      skipped: 0,
      details: [],
      error: "Ek baar mein 50 se zyada contacts ko template na bhejein — chhote batch mein bhejein.",
    };
  }

  const supabase = await createClient();
  const { data, error } = await supabase.functions.invoke("whatsapp-send-template", {
    body: { contact_ids: contactIds, ...(template ? { template } : {}) },
  });

  if (error) {
    // Edge Function returned non-2xx (e.g. 503 "not configured yet") — surface its own message.
    const context = (error as { context?: { json?: () => Promise<{ error?: string }> } }).context;
    const parsed = await context?.json?.().catch(() => null);
    return {
      sent: 0,
      failed: 0,
      skipped: 0,
      details: [],
      error: parsed?.error || error.message || "Template bhejne mein error aaya.",
    };
  }

  revalidatePath("/acquisition");
  return data as SendTemplateResult;
}
