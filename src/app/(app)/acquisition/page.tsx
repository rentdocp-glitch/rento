import { createClient } from "@/lib/supabase/server";
import { Card, CardContent } from "@/components/ui/card";
import { AcquisitionBulkUploadDialog } from "@/components/features/acquisition/acquisition-bulk-upload-dialog";
import { AcquisitionTable } from "@/components/features/acquisition/acquisition-table";
import { Button } from "@/components/ui/button";
import type { AcquisitionStatus } from "@/types/database";

export const dynamic = "force-dynamic";

const SELECT_CLASS =
  "flex h-10 w-full rounded-md border border-gray-300 bg-white px-3 py-2 text-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500 sm:w-auto";

const INPUT_CLASS =
  "flex h-10 w-24 rounded-md border border-gray-300 bg-white px-3 py-2 text-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-500";

// Outreach-batch defaults: these two statuses are the only ones still worth
// sending the "has this been rented?" template to (see SENDABLE_STATUSES in
// AcquisitionTable) — everything else has already been actioned one way or
// another, so there's no reason to offer them as a batch filter.
const BATCH_STATUSES = ["Daily Data", "New Data"] as const satisfies readonly AcquisitionStatus[];

export default async function AcquisitionPage({
  searchParams,
}: {
  searchParams: Promise<{ locality?: string; status?: string; batch?: string }>;
}) {
  const params = await searchParams;
  const supabase = await createClient();

  // Batch mode kicks in only once a locality is actually picked — otherwise
  // this page behaves exactly as it always did (most recent 150 contacts,
  // any status), so nothing breaks for people just browsing the list.
  const locality = params.locality;
  const batchMode = Boolean(locality);
  const status = (params.status && BATCH_STATUSES.includes(params.status as (typeof BATCH_STATUSES)[number])
    ? params.status
    // Default to "Daily Data" — the owner's chosen outreach plan is to work
    // through fresh daily-added leads area-by-area first, before touching
    // the older "New Data" bulk-import backlog.
    : "Daily Data") as (typeof BATCH_STATUSES)[number];
  const batchSize = Math.min(Math.max(Number(params.batch) || 30, 1), 200);

  // Distinct localities still sitting in the two sendable buckets, with how
  // many contacts are in each — this is what turns "konsa batch select karna
  // hai" into an actual dropdown instead of a one-off query someone has to
  // ask for every time.
  const { data: localityRows } = await supabase
    .from("acquisition_contacts")
    .select("locality")
    .in("acquisition_status", BATCH_STATUSES)
    .not("locality", "is", null);

  const localityCounts = new Map<string, number>();
  for (const row of localityRows || []) {
    const key = (row.locality || "").trim();
    if (!key) continue;
    localityCounts.set(key, (localityCounts.get(key) || 0) + 1);
  }
  const localities = Array.from(localityCounts.entries()).sort((a, b) => b[1] - a[1]);

  let query = supabase
    .from("acquisition_contacts")
    .select("id, owner_name, phone, locality, property_description, acquisition_status, import_source, created_at")
    .order("created_at", { ascending: batchMode }) // batch mode: oldest first (clear the old backlog in order)
    .limit(batchMode ? batchSize : 150);

  if (locality) {
    query = query.eq("locality", locality).eq("acquisition_status", status).or("opted_out.is.null,opted_out.eq.false");
  }

  const { data: contacts, error } = await query;

  const totalMatching = locality ? localityCounts.get(locality) || 0 : null;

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
          <form className="flex flex-col gap-3 border-b border-gray-200 pb-4 mb-4 sm:flex-row sm:items-end sm:gap-3">
            <div className="flex flex-col gap-1">
              <label className="text-xs font-medium text-gray-600">Area / Locality</label>
              <select name="locality" defaultValue={params.locality || ""} className={SELECT_CLASS}>
                <option value="">-- Batch ke liye area chunein --</option>
                {localities.map(([name, count]) => (
                  <option key={name} value={name}>
                    {name} ({count})
                  </option>
                ))}
              </select>
            </div>
            <div className="flex flex-col gap-1">
              <label className="text-xs font-medium text-gray-600">Status</label>
              <select name="status" defaultValue={status} className={SELECT_CLASS}>
                {BATCH_STATUSES.map((s) => (
                  <option key={s} value={s}>
                    {s}
                  </option>
                ))}
              </select>
            </div>
            <div className="flex flex-col gap-1">
              <label className="text-xs font-medium text-gray-600">Batch size</label>
              <input type="number" name="batch" min={1} max={200} defaultValue={batchSize} className={INPUT_CLASS} />
            </div>
            <Button type="submit" size="sm" className="sm:mb-0">
              Batch dikhayein
            </Button>
            {batchMode && (
              <a href="/acquisition" className="text-xs text-gray-500 underline self-center">
                Filter hatayein
              </a>
            )}
          </form>

          {batchMode && (
            <p className="mb-2 text-xs text-gray-500">
              <strong>{params.locality}</strong> mein <strong>{status}</strong> status wale total{" "}
              <strong>{totalMatching}</strong> contacts hain — neeche sabse purane <strong>{contacts?.length || 0}</strong>{" "}
              dikhaye gaye hain (opted-out chhodkar).
            </p>
          )}

          {error && <p className="pb-2 text-sm text-red-600">{error.message}</p>}
          <AcquisitionTable contacts={contacts || []} />
        </CardContent>
      </Card>
    </div>
  );
}
