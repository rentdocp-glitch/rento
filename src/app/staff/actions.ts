"use server";

import { createClient, createAdminClient } from "@/lib/supabase/server";
import { staffSchema } from "@/lib/validation/staff";
import { revalidatePath } from "next/cache";
import type { StaffRole } from "@/types/database";

export interface StaffActionResult {
  success?: boolean;
  error?: string;
  temporaryPassword?: string;
}

async function requireSuperAdminOrManager() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) return { ok: false as const, error: "Login zaroori hai." };

  const { data: profile } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user.id)
    .maybeSingle();

  if (!profile || !["super_admin", "manager"].includes(profile.role)) {
    return { ok: false as const, error: "Is kaam ke liye permission nahi hai." };
  }
  return { ok: true as const };
}

function generateTempPassword(): string {
  const chars = "ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789";
  let out = "";
  for (let i = 0; i < 10; i++) out += chars[Math.floor(Math.random() * chars.length)];
  return out;
}

export async function createStaffAction(formData: FormData): Promise<StaffActionResult> {
  const guard = await requireSuperAdminOrManager();
  if (!guard.ok) return { error: guard.error };

  const raw = Object.fromEntries(formData.entries());
  const parsed = staffSchema.safeParse(raw);
  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const admin = createAdminClient();
  const tempPassword = generateTempPassword();

  const { data: created, error: authErr } = await admin.auth.admin.createUser({
    email: parsed.data.email,
    password: tempPassword,
    email_confirm: true,
  });

  if (authErr || !created.user) {
    return { error: "Login account banane mein error: " + (authErr?.message || "unknown") };
  }

  const { error: profileErr } = await admin.from("profiles").insert({
    id: created.user.id,
    full_name: parsed.data.full_name,
    email: parsed.data.email,
    phone: parsed.data.phone || null,
    role: parsed.data.role,
    active: true,
  });

  if (profileErr) {
    return { error: "Profile save fail hua: " + profileErr.message };
  }

  revalidatePath("/staff");
  return { success: true, temporaryPassword: tempPassword };
}

export async function updateStaffRoleAction(staffId: string, role: StaffRole) {
  const guard = await requireSuperAdminOrManager();
  if (!guard.ok) return { error: guard.error };

  const supabase = await createClient();
  const { error } = await supabase.from("profiles").update({ role }).eq("id", staffId);
  if (error) return { error: error.message };
  revalidatePath("/staff");
  return { success: true };
}

export async function toggleStaffActiveAction(staffId: string, active: boolean) {
  const guard = await requireSuperAdminOrManager();
  if (!guard.ok) return { error: guard.error };

  const supabase = await createClient();
  const { error } = await supabase.from("profiles").update({ active }).eq("id", staffId);
  if (error) return { error: error.message };
  revalidatePath("/staff");
  return { success: true };
}
