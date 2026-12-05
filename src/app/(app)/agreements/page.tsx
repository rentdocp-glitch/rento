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
import { AgreementFormDialog, type PropertyOption } from "@/components/features/agreements/agreement-form-dialog";
import { AgreementStatusSelect } from "@/components/features/agreements/agreement-status-select";
import { formatDateDMY, formatINR } from "@/lib/utils";
import Link from "next/link";

export const dynamic = "force-dynamic";

export default async function AgreementsPage() {
  const supabase = await createClient();

  const { data: agreements, error } = await supabase
    .from("agreements")
    .select(
      "id, agreement_number, monthly_rent, start_date, end_date, status, owner:customers!agreements_owner_id_fkey(full_name,mobile), tenant:customers!agreements_tenant_id_fkey(full_name,mobile), properties(society_name,flat_number,locality)"
    )
    .order("created_at", { ascending: false })
    .limit(150);

  const { data: propertyRows } = await supabase
    .from("properties")
    .select("id, society_name, flat_number, locality, owner_id")
    .not("owner_id", "is", null)
    .order("created_at", { ascending: false })
    .limit(300);

  const properties: PropertyOption[] = (propertyRows || []).map((p) => ({
    id: p.id,
    label: [p.flat_number, p.society_name, p.locality].filter(Boolean).join(", ") || p.id,
  }));

  const today = new Date();
  const in30 = new Date();
  in30.setDate(today.getDate() + 30);

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Agreements</h1>
          <p className="text-sm text-gray-500">Rent agreement registrations aur unka status.</p>
        </div>
        <AgreementFormDialog properties={properties} />
      </div>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Agreement #</TableHead>
                <TableHead>Property</TableHead>
                <TableHead>Owner</TableHead>
                <TableHead>Tenant</TableHead>
                <TableHead>Rent</TableHead>
                <TableHead>End Date</TableHead>
                <TableHead>Status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(agreements || []).map((a) => {
                const expiringSoon =
                  a.end_date &&
                  new Date(a.end_date) <= in30 &&
                  new Date(a.end_date) >= today &&
                  a.status !== "Cancelled";
                const propLabel = a.properties
                  ? [a.properties.flat_number, a.properties.society_name, a.properties.locality]
                      .filter(Boolean)
                      .join(", ")
                  : "—";
                return (
                  <TableRow key={a.id}>
                    <TableCell className="font-medium">
                      <Link href={`/agreements/${a.id}`} className="hover:underline">
                        {a.agreement_number || "View"}
                      </Link>
                    </TableCell>
                    <TableCell className="max-w-56 truncate" title={propLabel}>
                      {propLabel}
                    </TableCell>
                    <TableCell>{a.owner?.full_name || "—"}</TableCell>
                    <TableCell>{a.tenant?.full_name || "—"}</TableCell>
                    <TableCell>{a.monthly_rent ? formatINR(a.monthly_rent) : "—"}</TableCell>
                    <TableCell>
                      <div className="flex items-center gap-1.5">
                        {formatDateDMY(a.end_date)}
                        {expiringSoon && (
                          <Badge variant="destructive" className="text-[10px]">
                            Expiring soon
                          </Badge>
                        )}
                      </div>
                    </TableCell>
                    <TableCell>
                      <AgreementStatusSelect agreementId={a.id} status={a.status} />
                    </TableCell>
                  </TableRow>
                );
              })}
              {(!agreements || agreements.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={7} className="py-8 text-center text-sm text-gray-500">
                    Koi agreement nahi mila.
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
