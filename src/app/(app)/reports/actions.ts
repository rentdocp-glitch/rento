"use server";

import { createClient } from "@/lib/supabase/server";

function toCSV(rows: Record<string, unknown>[], columns: string[]): string {
  const escape = (v: unknown) => {
    const s = v === null || v === undefined ? "" : String(v);
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const header = columns.join(",");
  const body = rows.map((r) => columns.map((c) => escape(r[c])).join(",")).join("\n");
  return header + "\n" + body;
}

export async function exportCustomersCSV(): Promise<{ csv?: string; error?: string }> {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("customers")
    .select("full_name, mobile, alternate_mobile, email, customer_type, locality, address, created_at")
    .is("archived_at", null)
    .order("created_at", { ascending: false });

  if (error) return { error: error.message };
  return {
    csv: toCSV(data || [], [
      "full_name",
      "mobile",
      "alternate_mobile",
      "email",
      "customer_type",
      "locality",
      "address",
      "created_at",
    ]),
  };
}

export async function exportAgreementsCSV(): Promise<{ csv?: string; error?: string }> {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("agreements")
    .select(
      "agreement_number, monthly_rent, security_deposit, start_date, end_date, status, owner:customers!agreements_owner_id_fkey(full_name,mobile), tenant:customers!agreements_tenant_id_fkey(full_name,mobile), properties(society_name,locality)"
    )
    .order("created_at", { ascending: false });

  if (error) return { error: error.message };

  const rows = (data || []).map((a) => ({
    agreement_number: a.agreement_number,
    owner_name: a.owner?.full_name,
    owner_mobile: a.owner?.mobile,
    tenant_name: a.tenant?.full_name,
    tenant_mobile: a.tenant?.mobile,
    property: a.properties ? `${a.properties.society_name || ""}, ${a.properties.locality || ""}` : "",
    monthly_rent: a.monthly_rent,
    security_deposit: a.security_deposit,
    start_date: a.start_date,
    end_date: a.end_date,
    status: a.status,
  }));

  return {
    csv: toCSV(rows, [
      "agreement_number",
      "owner_name",
      "owner_mobile",
      "tenant_name",
      "tenant_mobile",
      "property",
      "monthly_rent",
      "security_deposit",
      "start_date",
      "end_date",
      "status",
    ]),
  };
}

export async function exportPaymentsCSV(): Promise<{ csv?: string; error?: string }> {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("payments")
    .select(
      "amount, payment_method, payment_date, payment_status, agreements(agreement_number, tenant:customers!agreements_tenant_id_fkey(full_name))"
    )
    .order("payment_date", { ascending: false });

  if (error) return { error: error.message };

  const rows = (data || []).map((p) => ({
    agreement_number: p.agreements?.agreement_number,
    tenant_name: p.agreements?.tenant?.full_name,
    amount: p.amount,
    payment_method: p.payment_method,
    payment_date: p.payment_date,
    payment_status: p.payment_status,
  }));

  return {
    csv: toCSV(rows, [
      "agreement_number",
      "tenant_name",
      "amount",
      "payment_method",
      "payment_date",
      "payment_status",
    ]),
  };
}
