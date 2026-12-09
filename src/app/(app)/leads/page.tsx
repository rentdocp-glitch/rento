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
import { LeadFormDialog } from "@/components/features/leads/lead-form-dialog";
import { LeadBulkUploadDialog } from "@/components/features/leads/lead-bulk-upload-dialog";
import { LeadStatusSelect } from "@/components/features/leads/lead-status-select";
import { LeadAssignSelect } from "@/components/features/leads/lead-assign-select";
import { formatDateDMY } from "@/lib/utils";

export const dynamic = "force-dynamic";

export default async function LeadsPage({
  searchParams,
}: {
  searchParams: Promise<{ filter?: string }>;
}) {
  const { filter } = await searchParams;
  const supabase = await createClient();

  let query = supabase
    .from("leads")
    .select(
      "id, lead_type, status, source, followup_date, assigned_to, created_at, customers(full_name, mobile)"
    )
    .order("created_at", { ascending: false })
    .limit(150);

  if (filter === "followup") {
    const today = new Date().toISOString().slice(0, 10);
    query = query.lte("followup_date", today).not("status", "in", "(Converted,Closed,Not Interested)");
  }

  const [{ data: leads, error }, { data: staffRows }] = await Promise.all([
    query,
    supabase.from("profiles").select("id, full_name").eq("active", true).order("full_name"),
  ]);
  const staff = staffRows || [];

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Leads</h1>
          <p className="text-sm text-gray-500">Owner aur tenant enquiries.</p>
        </div>
        <div className="flex gap-2">
          <LeadBulkUploadDialog />
          <LeadFormDialog />
        </div>
      </div>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Name</TableHead>
                <TableHead>Mobile</TableHead>
                <TableHead>Type</TableHead>
                <TableHead>Source</TableHead>
                <TableHead>Follow-up</TableHead>
                <TableHead>Assigned To</TableHead>
                <TableHead>Status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(leads || []).map((lead) => (
                <TableRow key={lead.id}>
                  <TableCell className="font-medium">{lead.customers?.full_name || "—"}</TableCell>
                  <TableCell>{lead.customers?.mobile || "—"}</TableCell>
                  <TableCell>
                    <Badge variant="secondary" className="capitalize">
                      {lead.lead_type}
                    </Badge>
                  </TableCell>
                  <TableCell>{lead.source || "—"}</TableCell>
                  <TableCell>{formatDateDMY(lead.followup_date)}</TableCell>
                  <TableCell>
                    <LeadAssignSelect leadId={lead.id} assignedTo={lead.assigned_to} staff={staff} />
                  </TableCell>
                  <TableCell>
                    <LeadStatusSelect leadId={lead.id} status={lead.status} />
                  </TableCell>
                </TableRow>
              ))}
              {(!leads || leads.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={7} className="py-8 text-center text-sm text-gray-500">
                    Koi lead nahi mila.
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
