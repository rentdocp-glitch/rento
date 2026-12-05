import { createClient } from "@/lib/supabase/server";
import { notFound } from "next/navigation";
import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import {
  Table,
  TableHeader,
  TableBody,
  TableRow,
  TableHead,
  TableCell,
} from "@/components/ui/table";
import { CustomerFormDialog } from "@/components/features/customers/customer-form-dialog";
import { DocumentViewButton } from "@/components/features/documents/document-row-actions";
import { formatDateDMY, formatINR } from "@/lib/utils";

export const dynamic = "force-dynamic";

export default async function CustomerDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const supabase = await createClient();

  const { data: customer } = await supabase
    .from("customers")
    .select(
      "id, full_name, mobile, alternate_mobile, email, customer_type, locality, address, notes, created_at"
    )
    .eq("id", id)
    .is("archived_at", null)
    .maybeSingle();

  if (!customer) notFound();

  const [{ data: ownerAgreements }, { data: tenantAgreements }, { data: documents }, { data: leads }] =
    await Promise.all([
      supabase
        .from("agreements")
        .select("id, agreement_number, monthly_rent, start_date, end_date, status")
        .eq("owner_id", id)
        .order("created_at", { ascending: false }),
      supabase
        .from("agreements")
        .select("id, agreement_number, monthly_rent, start_date, end_date, status")
        .eq("tenant_id", id)
        .order("created_at", { ascending: false }),
      supabase
        .from("documents")
        .select("id, document_type, storage_path, verification_status, created_at")
        .eq("customer_id", id)
        .order("created_at", { ascending: false }),
      supabase
        .from("leads")
        .select("id, lead_type, status, source, created_at")
        .eq("customer_id", id)
        .order("created_at", { ascending: false }),
    ]);

  const agreements = [
    ...(ownerAgreements || []).map((a) => ({ ...a, role: "Owner" as const })),
    ...(tenantAgreements || []).map((a) => ({ ...a, role: "Tenant" as const })),
  ].sort((a, b) => (a.start_date || "") < (b.start_date || "") ? 1 : -1);

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <Link
            href="/customers"
            className="mb-1 flex items-center gap-1 text-xs text-gray-500 hover:text-gray-700"
          >
            <ArrowLeft className="h-3 w-3" /> Customers
          </Link>
          <h1 className="text-xl font-semibold">{customer.full_name}</h1>
          <p className="text-sm text-gray-500">
            {customer.mobile} · Customer since {formatDateDMY(customer.created_at)}
          </p>
        </div>
        <CustomerFormDialog customer={customer} />
      </div>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">Details</CardTitle>
        </CardHeader>
        <CardContent className="grid grid-cols-1 gap-4 text-sm sm:grid-cols-2">
          <div>
            <p className="text-xs text-gray-500">Type</p>
            <Badge variant="secondary" className="mt-0.5 capitalize">
              {customer.customer_type}
            </Badge>
          </div>
          <div>
            <p className="text-xs text-gray-500">Alternate Mobile</p>
            <p>{customer.alternate_mobile || "—"}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">Email</p>
            <p>{customer.email || "—"}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">Locality</p>
            <p>{customer.locality || "—"}</p>
          </div>
          <div className="sm:col-span-2">
            <p className="text-xs text-gray-500">Address</p>
            <p>{customer.address || "—"}</p>
          </div>
          {customer.notes && (
            <div className="sm:col-span-2">
              <p className="text-xs text-gray-500">Notes</p>
              <p>{customer.notes}</p>
            </div>
          )}
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">Agreements ({agreements.length})</CardTitle>
        </CardHeader>
        <CardContent className="p-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Agreement #</TableHead>
                <TableHead>Role</TableHead>
                <TableHead>Rent</TableHead>
                <TableHead>End Date</TableHead>
                <TableHead>Status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {agreements.map((a) => (
                <TableRow key={a.id + a.role}>
                  <TableCell className="font-medium">{a.agreement_number || "—"}</TableCell>
                  <TableCell>{a.role}</TableCell>
                  <TableCell>{a.monthly_rent ? formatINR(a.monthly_rent) : "—"}</TableCell>
                  <TableCell>{formatDateDMY(a.end_date)}</TableCell>
                  <TableCell>
                    <Badge variant="secondary">{a.status}</Badge>
                  </TableCell>
                </TableRow>
              ))}
              {agreements.length === 0 && (
                <TableRow>
                  <TableCell colSpan={5} className="py-6 text-center text-sm text-gray-500">
                    Koi agreement nahi mila.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      <div className="grid gap-4 lg:grid-cols-2">
        <Card>
          <CardHeader>
            <CardTitle className="text-base">Leads ({leads?.length || 0})</CardTitle>
          </CardHeader>
          <CardContent className="flex flex-col gap-3">
            {(leads || []).map((lead) => (
              <div key={lead.id} className="flex items-center justify-between text-sm">
                <div>
                  <p className="font-medium capitalize">{lead.lead_type}</p>
                  <p className="text-xs text-gray-500">
                    {lead.source || "—"} · {formatDateDMY(lead.created_at)}
                  </p>
                </div>
                <Badge variant="secondary">{lead.status}</Badge>
              </div>
            ))}
            {(!leads || leads.length === 0) && (
              <p className="text-sm text-gray-500">Koi lead nahi mila.</p>
            )}
          </CardContent>
        </Card>

        <Card>
          <CardHeader>
            <CardTitle className="text-base">Documents ({documents?.length || 0})</CardTitle>
          </CardHeader>
          <CardContent className="flex flex-col gap-3">
            {(documents || []).map((doc) => (
              <div key={doc.id} className="flex items-center justify-between text-sm">
                <div>
                  <p className="font-medium capitalize">{doc.document_type}</p>
                  <p className="text-xs text-gray-500">{formatDateDMY(doc.created_at)}</p>
                </div>
                <div className="flex items-center gap-2">
                  <Badge variant="secondary" className="capitalize">
                    {doc.verification_status}
                  </Badge>
                  <DocumentViewButton storagePath={doc.storage_path} />
                </div>
              </div>
            ))}
            {(!documents || documents.length === 0) && (
              <p className="text-sm text-gray-500">Koi document upload nahi hua.</p>
            )}
          </CardContent>
        </Card>
      </div>
    </div>
  );
}
