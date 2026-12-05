import { createClient } from "@/lib/supabase/server";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import {
  Table,
  TableHeader,
  TableBody,
  TableRow,
  TableHead,
  TableCell,
} from "@/components/ui/table";
import {
  DocumentUploadDialog,
  type CustomerOption,
  type AgreementOption,
} from "@/components/features/documents/document-upload-dialog";
import {
  DocumentVerificationSelect,
  DocumentViewButton,
  DocumentDeleteButton,
} from "@/components/features/documents/document-row-actions";
import { DOCUMENT_TYPE_LABELS } from "@/lib/validation/document";
import { formatDateDMY } from "@/lib/utils";
import type { DocumentType } from "@/types/database";

export const dynamic = "force-dynamic";

export default async function DocumentsPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { data: me } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user?.id || "")
    .maybeSingle();

  const canManage = Boolean(me && ["super_admin", "manager"].includes(me.role));

  const [{ data: documents, error }, { data: customerRows }, { data: agreementRows }] = await Promise.all([
    supabase
      .from("documents")
      .select(
        "id, document_type, storage_path, verification_status, created_at, customers(full_name), agreements(agreement_number)"
      )
      .order("created_at", { ascending: false })
      .limit(200),
    supabase
      .from("customers")
      .select("id, full_name, mobile")
      .is("archived_at", null)
      .order("created_at", { ascending: false })
      .limit(300),
    supabase
      .from("agreements")
      .select("id, agreement_number")
      .order("created_at", { ascending: false })
      .limit(300),
  ]);

  const customers: CustomerOption[] = (customerRows || []).map((c) => ({
    id: c.id,
    label: `${c.full_name} (${c.mobile})`,
  }));

  const agreements: AgreementOption[] = (agreementRows || []).map((a) => ({
    id: a.id,
    label: a.agreement_number || a.id,
  }));

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Documents</h1>
          <p className="text-sm text-gray-500">
            KYC aur agreement documents — Aadhaar, PAN, property papers, drafts.
          </p>
        </div>
        <DocumentUploadDialog customers={customers} agreements={agreements} />
      </div>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Type</TableHead>
                <TableHead>Linked To</TableHead>
                <TableHead>Uploaded</TableHead>
                <TableHead>Status</TableHead>
                <TableHead className="text-right">Actions</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(documents || []).map((d) => {
                const linked =
                  d.customers?.full_name ||
                  (d.agreements?.agreement_number ? `Agreement ${d.agreements.agreement_number}` : "—");
                return (
                  <TableRow key={d.id}>
                    <TableCell>
                      <Badge variant="outline">
                        {DOCUMENT_TYPE_LABELS[d.document_type as DocumentType] || d.document_type}
                      </Badge>
                    </TableCell>
                    <TableCell>{linked}</TableCell>
                    <TableCell className="text-sm text-gray-500">{formatDateDMY(d.created_at)}</TableCell>
                    <TableCell>
                      <DocumentVerificationSelect
                        documentId={d.id}
                        status={d.verification_status}
                        canVerify={canManage}
                      />
                    </TableCell>
                    <TableCell>
                      <div className="flex items-center justify-end gap-1">
                        <DocumentViewButton storagePath={d.storage_path} />
                        <DocumentDeleteButton documentId={d.id} storagePath={d.storage_path} canDelete={canManage} />
                      </div>
                    </TableCell>
                  </TableRow>
                );
              })}
              {(!documents || documents.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={5} className="py-8 text-center text-sm text-gray-500">
                    Koi document upload nahi hua abhi tak.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>
    </div>
  );
}
