"use server";

import { createClient } from "@/lib/supabase/server";
import { paymentSchema, expenseSchema } from "@/lib/validation/payment";
import { revalidatePath } from "next/cache";

export interface ActionResult {
  success?: boolean;
  error?: string;
}

async function requireAccountsAccess() {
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

  if (!profile || !["super_admin", "manager", "accounts"].includes(profile.role)) {
    return { ok: false as const, error: "Is kaam ke liye permission nahi hai." };
  }
  return { ok: true as const };
}

export async function createPaymentAction(formData: FormData): Promise<ActionResult> {
  const guard = await requireAccountsAccess();
  if (!guard.ok) return { error: guard.error };

  const raw = Object.fromEntries(formData.entries());
  const parsed = paymentSchema.safeParse(raw);
  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();
  const { data: agreement } = await supabase
    .from("agreements")
    .select("tenant_id")
    .eq("id", parsed.data.agreement_id)
    .maybeSingle();

  const { error } = await supabase.from("payments").insert({
    agreement_id: parsed.data.agreement_id,
    customer_id: agreement?.tenant_id || null,
    amount: parsed.data.amount,
    payment_method: parsed.data.payment_method,
    transaction_reference: parsed.data.transaction_reference || null,
    payment_status: parsed.data.payment_status,
    payment_date: parsed.data.payment_date,
  });

  if (error) return { error: "Save fail hua: " + error.message };

  revalidatePath("/payments");
  revalidatePath("/dashboard");
  return { success: true };
}

export async function createExpenseAction(formData: FormData): Promise<ActionResult> {
  const guard = await requireAccountsAccess();
  if (!guard.ok) return { error: guard.error };

  const raw = Object.fromEntries(formData.entries());
  const parsed = expenseSchema.safeParse(raw);
  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { error } = await supabase.from("expenses").insert({
    category: parsed.data.category,
    description: parsed.data.description || null,
    amount: parsed.data.amount,
    expense_date: parsed.data.expense_date,
    created_by: user?.id || null,
  });

  if (error) return { error: "Save fail hua: " + error.message };

  revalidatePath("/payments");
  return { success: true };
}
