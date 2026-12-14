import { createClient } from "@/lib/supabase/server";
import { Card, CardContent } from "@/components/ui/card";
import { AcquisitionBulkUploadDialog } from "@/components/features/acquisition/acquisition-bulk-upload-dialog";
import { AcquisitionTable } from "@/components/features/acquisition/acquisition-table";

export const dynamic = "force-dynamic";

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
        <CardContent className="p-4">
          {error && <p className="pb-2 text-sm text-red-600">{error.message}</p>}
          <AcquisitionTable contacts={contacts || []} />
        </CardContent>
      </Card>
    </div>
  );
}
