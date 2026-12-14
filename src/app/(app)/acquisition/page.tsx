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
import { AcquisitionBulkUploadDialog } from "@/components/features/acquisition/acquisition-bulk-upload-dialog";
import { formatDateDMY } from "@/lib/utils";
import type { AcquisitionStatus } from "@/types/database";

export const dynamic = "force-dynamic";

// Same bucket -> colour mapping the mobile app uses (see statusColor() in
// mobile-app/lib/main.dart): "Daily Data" and "New Data" are the two
// not-yet-actioned buckets, both shown as amber; everything past that is
// either in-progress (blue), a good outcome (green) or a dead end (red).
function statusVariant(
  status: AcquisitionStatus
): "secondary" | "default" | "destructive" | "success" | "warning" {
  if (status === "Daily Data" || status === "New Data") return "warning";
  if (status === "Converted" || status === "Interested" || status === "Tenant Finalized") return "success";
  if (status === "Not Interested" || status === "Invalid Number" || status === "Do Not Contact") return "destructive";
  return "secondary";
}

export default async function AcquisitionPage() {
  const supabase = await createClient();

  const { data: contacts, error } = await supabase
    .from("acquisition_contacts")
    .select("id, owner_name, phone, locality, property_description, acquisition_status, import_source, created_at")
    .order("created_at", { ascending: false })
    .limit(150);

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Acquisition Contacts</h1>
          <p className="text-sm text-gray-500">
            Flat-owner leads — &quot;has this been rented?&quot; outreach ke liye. Yahi data mobile app ke
            Acquisition Contacts se bhi connected hai.
          </p>
        </div>
        <AcquisitionBulkUploadDialog />
      </div>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Owner</TableHead>
                <TableHead>Phone</TableHead>
                <TableHead>Locality</TableHead>
                <TableHead>Property</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Source</TableHead>
                <TableHead>Added</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(contacts || []).map((c) => (
                <TableRow key={c.id}>
                  <TableCell className="font-medium">{c.owner_name || "—"}</TableCell>
                  <TableCell>{c.phone}</TableCell>
                  <TableCell>{c.locality || "—"}</TableCell>
                  <TableCell className="max-w-[220px] truncate">{c.property_description || "—"}</TableCell>
                  <TableCell>
                    <Badge variant={statusVariant(c.acquisition_status)}>{c.acquisition_status}</Badge>
                  </TableCell>
                  <TableCell className="text-xs text-gray-500">{c.import_source || "—"}</TableCell>
                  <TableCell>{formatDateDMY(c.created_at)}</TableCell>
                </TableRow>
              ))}
              {(!contacts || contacts.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={7} className="py-8 text-center text-sm text-gray-500">
                    Koi acquisition contact nahi mila. Upar &quot;Bulk Upload&quot; se Excel/Sheet data upload
                    karein.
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
