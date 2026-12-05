"use server";

import { createClient } from "@/lib/supabase/server";
import {
  documentUploadSchema,
  MAX_DOCUMENT_BYTES,
  ALLOWED_DOCUMENT_MIME_TYPES,
} from "@/lib/validation/document";
import { revalidatePath } from "next/cache";
import type { VerificationStatus } from "@/types/database";

export interface ActionResult {
  success?: boolean;
  error?: string;
}

const BUCKET = "documents";

export async function uploadDocumentAction(formData: FormData): Promise<ActionResult> {
  const file = formData.get("file");
  if (!(file instanceof File) || file.size === 0) {
    return { error: "File chunein." };
  }
  if (file.size > MAX_DOCUMENT_BYTES) {
    return { error: "File 10 MB se chhoti honi chahiye." };
  }
  if (!ALLOWED_DOCUMENT_MIME_TYPES.includes(file.type as (typeof ALLOWED_DOCUMENT_MIME_TYPES)[number])) {
    return { error: "Sirf JPG, PNG, WEBP ya PDF allowed hai." };
  }

  const raw = Object.fromEntries(formData.entries());
  const parsed = documentUploadSchema.safeParse(raw);
  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  const folder = parsed.data.agreement_id || parsed.data.customer_id || "misc";
  const safeName = file.name.replace(/[^a-zA-Z0-9.\-_]/g, "_").slice(-80);
  const storagePath = `${folder}/${parsed.data.document_type}-${Date.now()}-${safeName}`;

  const { error: uploadError } = await supabase.storage
    .from(BUCKET)
    .upload(storagePath, file, { contentType: file.type, upsert: false });

  if (uploadError) {
    return { error: "Upload fail hua: " + uploadError.message };
  }

  const { error: insertError } = await supabase.from("documents").insert({
    customer_id: parsed.data.customer_id || null,
    agreement_id: parsed.data.agreement_id || null,
    document_type: parsed.data.document_type,
    storage_path: storagePath,
    uploaded_by: user?.id || null,
  });

  if (insertError) {
    // best-effort cleanup so we don't leave an orphaned file in storage
    await supabase.storage.from(BUCKET).remove([storagePath]);
    return { error: "Save fail hua: " + insertError.message };
  }

  revalidatePath("/documents");
  return { success: true };
}

export async function updateVerificationAction(
  id: string,
  status: VerificationStatus
): Promise<ActionResult> {
  const supabase = await createClient();

  const {
    data: { user },
  } = await supabase.auth.getUser();
  const { data: me } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user?.id || "")
    .maybeSingle();
  if (!me || !["super_admin", "manager"].includes(me.role)) {
    return { error: "Verification status change karne ki permission nahi hai." };
  }

  const { error } = await supabase.from("documents").update({ verification_status: status }).eq("id", id);

  if (error) {
    return { error: error.message };
  }

  revalidatePath("/documents");
  return { success: true };
}

export async function deleteDocumentAction(id: string, storagePath: string): Promise<ActionResult> {
  const supabase = await createClient();

  // The UI only shows the delete button to super_admin/manager, but that's
  // just hiding a button — anyone could still call this server action
  // directly. Enforce the same restriction here, server-side, since the
  // database RLS policy for `documents` allows ALL active staff to delete.
  const {
    data: { user },
  } = await supabase.auth.getUser();
  const { data: me } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user?.id || "")
    .maybeSingle();
  if (!me || !["super_admin", "manager"].includes(me.role)) {
    return { error: "Document delete karne ki permission nahi hai." };
  }

  const { error: storageError } = await supabase.storage.from(BUCKET).remove([storagePath]);
  if (storageError) {
    return { error: "File delete fail hua: " + storageError.message };
  }

  const { error } = await supabase.from("documents").delete().eq("id", id);
  if (error) {
    return { error: error.message };
  }

  revalidatePath("/documents");
  return { success: true };
}

export async function getSignedDocumentUrlAction(
  storagePath: string
): Promise<{ url?: string; error?: string }> {
  const supabase = await createClient();
  const { data, error } = await supabase.storage.from(BUCKET).createSignedUrl(storagePath, 60 * 5);

  if (error || !data) {
    return { error: error?.message || "Link generate nahi hua." };
  }
  return { url: data.signedUrl };
}
