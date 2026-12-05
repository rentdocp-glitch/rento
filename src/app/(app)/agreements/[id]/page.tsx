import { createClient } from "@/lib/supabase/server";
import { notFound } from "next/navigation";
import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { AgreementStatusSelect } from "@/components/features/agreements/agreement-status-select";
import { DocumentViewButton } from "@/components/features/documents/document-row-actions";
import { PrintButton } from "@/components/features/agreements/print-button";
import { formatDateDMY, formatINR } from "@/lib/utils";

export const dynamic = "force-dynamic";

export default async function AgreementDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const supabase = await createClient();

  const { data: agreement } = await supabase
    .from("agreements")
    .select(
      "id, agreement_number, agreement_type, monthly_rent, security_deposit, duration_months, start_date, end_date, service_fee, status, appointment_date, registration_reference, notes, created_at, owner:customers!agreements_owner_id_fkey(id,full_name,mobile,address), tenant:customers!agreements_tenant_id_fkey(id,full_name,mobile,address), properties(society_name,flat_number,locality,full_address)"
    )
    .eq("id", id)
    .maybeSingle();

  if (!agreement) notFound();

  const { data: documents } = await supabase
    .from("documents")
    .select("id, document_type, storage_path, verification_status, created_at")
    .eq("agreement_id", id)
    .order("created_at", { ascending: false });

  const propLabel = agreement.properties
    ? [agreement.properties.flat_number, agreement.properties.society_name, agreement.properties.locality]
        .filter(Boolean)
        .join(", ")
    : "—";

  return (
    <div className="flex flex-col gap-4 print:gap-2">
      <div className="flex items-center justify-between print:hidden">
        <div>
          <Link
            href="/agreements"
            className="mb-1 flex items-center gap-1 text-xs text-gray-500 hover:text-gray-700"
          >
            <ArrowLeft className="h-3 w-3" /> Agreements
          </Link>
          <h1 className="text-xl font-semibold">
            {agreement.agreement_number || "Agreement"}
          </h1>
          <p className="text-sm text-gray-500">{propLabel}</p>
        </div>
        <div className="flex items-center gap-2">
          <AgreementStatusSelect agreementId={agreement.id} status={agreement.status} />
          <PrintButton />
        </div>
      </div>

      <div className="hidden print:block">
        <h1 className="text-lg font-semibold">RENTO CRM — {agreement.agreement_number || "Agreement"}</h1>
        <p className="text-sm">{propLabel}</p>
      </div>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">Agreement Details</CardTitle>
        </CardHeader>
        <CardContent className="grid grid-cols-1 gap-4 text-sm sm:grid-cols-3">
          <div>
            <p className="text-xs text-gray-500">Type</p>
            <p className="capitalize">{agreement.agreement_type || "—"}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">Monthly Rent</p>
            <p>{agreement.monthly_rent ? formatINR(agreement.monthly_rent) : "—"}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">Security Deposit</p>
            <p>{agreement.security_deposit ? formatINR(agreement.security_deposit) : "—"}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">Duration</p>
            <p>{agreement.duration_months ? `${agreement.duration_months} months` : "—"}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">Start Date</p>
            <p>{formatDateDMY(agreement.start_date)}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">End Date</p>
            <p>{formatDateDMY(agreement.end_date)}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">Service Fee</p>
            <p>{agreement.service_fee ? formatINR(agreement.service_fee) : "—"}</p>
          </div>
          <div>
            <p className="text-xs text-gray-500">Status</p>
            <Badge variant="secondary" className="mt-0.5">
              {agreement.status}
            </Badge>
          </div>
          <div>
            <p className="text-xs text-gray-500">Registration Reference</p>
            <p>{agreement.registration_reference || "—"}</p>
          </div>
          {agreement.notes && (
            <div className="sm:col-span-3">
              <p className="text-xs text-gray-500">Notes</p>
              <p>{agreement.notes}</p>
            </div>
          )}
        </CardContent>
      </Card>

      <div className="grid gap-4 sm:grid-cols-2">
        <Card>
          <CardHeader>
            <CardTitle className="text-base">Owner</CardTitle>
          </CardHeader>
          <CardContent className="text-sm">
            <p className="font-medium">{agreement.owner?.full_name || "—"}</p>
            <p className="text-gray-500">{agreement.owner?.mobile}</p>
            <p className="mt-1 text-gray-500">{agreement.owner?.address || "—"}</p>
          </CardContent>
        </Card>
        <Card>
          <CardHeader>
            <CardTitle className="text-base">Tenant</CardTitle>
          </CardHeader>
          <CardContent className="text-sm">
            <p className="font-medium">{agreement.tenant?.full_name || "—"}</p>
            <p className="text-gray-500">{agreement.tenant?.mobile}</p>
            <p className="mt-1 text-gray-500">{agreement.tenant?.address || "—"}</p>
          </CardContent>
        </Card>
      </div>

      <Card className="print:hidden">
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
            <p className="text-sm text-gray-500">
              Is agreement ke saath abhi koi document linked nahi hai. Documents page se upload
              karte waqt yeh agreement select karein.
            </p>
          )}
        </CardContent>
      </Card>
    </div>
  );
}
