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
import { LeadStatusSelect } from "@/components/features/leads/lead-status-select";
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
    .select("id, lead_type, status, source, followup_date, created_at, customers(full_name, mobile)")
    .order("created_at", { ascending: false })
    .limit(150);

  if (filter === "followup") {
    const today = new Date().toISOString().slice(0, 10);
    query = query.lte("followup_date", today).not("status", "in", "(Converted,Closed,Not Interested)");
  }

  const { data: leads, error } = await query;

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Leads</h1>
          <p className="text-sm text-gray-500">Owner aur tenant enquiries.</p>
        </div>
        <LeadFormDialog />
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
                    <LeadStatusSelect leadId={lead.id} status={lead.status} />
                  </TableCell>
                </TableRow>
              ))}
              {(!leads || leads.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={6} className="py-8 text-center text-sm text-gray-500">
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
