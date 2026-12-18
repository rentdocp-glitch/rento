"use client";

import { useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogFooter,
  DialogTrigger,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import {
  bulkCreateAcquisitionContactsAction,
  type BulkAcquisitionRow,
  type BulkAcquisitionResult,
} from "@/app/(app)/acquisition/actions";
import { UploadCloud, ClipboardCopy } from "lucide-react";

// Column order matches the Flutter app's _acqImportFields exactly, so a
// sheet built here (or with the Google Sheet template shared from the app)
// pastes into either side's import screen with identical auto-mapping.
const COLUMNS = [
  "owner_name",
  "phone",
  "property_type",
  "society_name",
  "flat_no",
  "floor",
  "road",
  "property_description",
  "locality",
  "pincode",
  "bhk",
  "sqft",
  "price_text",
  "remarks",
] as const;

const SAMPLE =
  "owner_name,phone,property_type,society_name,flat_no,floor,road,property_description,locality,pincode,bhk,sqft,price_text,remarks\n" +
  "Rajesh Kumar,9876543210,Residential,Shree Sai Apartments,A-304,3rd Floor,Sinhagad Road,2BHK flat near market,Sinhagad Road,411041,2,850,13500,Interested in long term tenant\n" +
  "Priya Sharma,9823456789,Residential,Om Sai Residency,B-12,1st Floor,Narhe Gaon Road,1BHK newly renovated,Narhe,411041,1,550,10000,Called once no response";

function detectDelimiter(firstLine: string): string {
  return firstLine.includes("\t") ? "\t" : ",";
}

function splitLine(line: string, delimiter: string): string[] {
  // Minimal CSV splitter: handles simple quoted fields, enough for
  // Excel/Google Sheets copy-paste (same approach as the Leads uploader).
  const out: string[] = [];
  let cur = "";
  let inQuotes = false;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (ch === '"') {
      inQuotes = !inQuotes;
    } else if (ch === delimiter && !inQuotes) {
      out.push(cur.trim());
      cur = "";
    } else {
      cur += ch;
    }
  }
  out.push(cur.trim());
  return out;
}

function parseRows(raw: string): BulkAcquisitionRow[] {
  const lines = raw
    .split(/\r\n|\r|\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0);
  if (lines.length === 0) return [];

  const delimiter = detectDelimiter(lines[0]);
  const headerCells = splitLine(lines[0], delimiter).map((c) =>
    c.toLowerCase().replace(/\s+/g, "_")
  );

  // Best-effort header auto-mapping (matches on column-name prefix, same
  // idea as the Flutter app's import screen) so header order doesn't have
  // to match COLUMNS exactly — only the header text needs to be close.
  const colIndex: Partial<Record<(typeof COLUMNS)[number], number>> = {};
  let looksLikeHeader = false;
  for (const field of COLUMNS) {
    const idx = headerCells.findIndex((h) => h.includes(field.split("_")[0]));
    if (idx >= 0) {
      colIndex[field] = idx;
      looksLikeHeader = true;
    }
  }
  const startIdx = looksLikeHeader ? 1 : 0;
  // No recognisable header -> assume the fixed COLUMNS order.
  if (!looksLikeHeader) {
    COLUMNS.forEach((field, i) => (colIndex[field] = i));
  }

  const rows: BulkAcquisitionRow[] = [];
  for (let i = startIdx; i < lines.length; i++) {
    const cells = splitLine(lines[i], delimiter);
    const get = (field: (typeof COLUMNS)[number]) => {
      const idx = colIndex[field];
      return idx !== undefined && idx < cells.length ? cells[idx] : "";
    };
    const phone = get("phone");
    if (!phone) continue;
    rows.push({
      owner_name: get("owner_name"),
      phone,
      property_type: get("property_type"),
      society_name: get("society_name"),
      flat_no: get("flat_no"),
      floor: get("floor"),
      road: get("road"),
      property_description: get("property_description"),
      locality: get("locality"),
      pincode: get("pincode"),
      bhk: get("bhk"),
      sqft: get("sqft"),
      price_text: get("price_text"),
      remarks: get("remarks"),
    });
  }
  return rows;
}

// Server action rejects anything over 500 rows in one call. Rather than make
// the owner split a big CSV by hand (he asked for this, 18 Dec 2026: "mai
// upload kr saku ye provision kr do, tum mat karo" — give him a way to do
// large uploads himself), the client auto-splits into batches this size and
// calls the action once per batch, showing progress as it goes.
const CHUNK_SIZE = 400;

export function AcquisitionBulkUploadDialog() {
  const router = useRouter();
  const fileInputRef = useRef<HTMLInputElement>(null);
  const [open, setOpen] = useState(false);
  const [text, setText] = useState("");
  const [pending, setPending] = useState(false);
  const [progress, setProgress] = useState<{ done: number; total: number } | null>(null);
  const [result, setResult] = useState<BulkAcquisitionResult | null>(null);

  function handleCopySample() {
    navigator.clipboard
      .writeText(SAMPLE)
      .then(() => toast.success("Sample format copy ho gaya — ab Excel/Sheets mein paste karein"))
      .catch(() => toast.error("Copy nahi ho paya, sample neeche se manually copy karein"));
  }

  function handleFilePick(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
    const name = file.name.toLowerCase();
    if (name.endsWith(".xlsx") || name.endsWith(".xls")) {
      toast.error(
        '.xlsx file seedha nahi padhi jaati — Excel mein "Save As" → CSV (Comma delimited) karke woh file chunein, ya seedha Excel se data copy karke neeche paste karein.'
      );
      e.target.value = "";
      return;
    }
    const reader = new FileReader();
    reader.onload = () => {
      setText(String(reader.result || ""));
      toast.success(`${file.name} load ho gayi — ab neeche "Upload" dabayein`);
    };
    reader.readAsText(file);
    e.target.value = "";
  }

  async function handleUpload() {
    const rows = parseRows(text);
    if (rows.length === 0) {
      toast.error("Koi valid row nahi mila. Sample format jaisa data paste/upload karein (phone column zaroori hai).");
      return;
    }
    setPending(true);
    setResult(null);

    // 18 Dec 2026: auto-split into <=CHUNK_SIZE batches so a large CSV
    // (hundreds or thousands of rows — e.g. a full "ALL localities" master
    // sheet) uploads in one click instead of the owner manually cutting it
    // into pieces under the server's 500-row cap. Each batch is a separate
    // call; if one batch fails, the ones already uploaded stay uploaded —
    // only that batch (and any after it) need a retry.
    const chunks: BulkAcquisitionRow[][] = [];
    for (let i = 0; i < rows.length; i += CHUNK_SIZE) {
      chunks.push(rows.slice(i, i + CHUNK_SIZE));
    }
    setProgress({ done: 0, total: chunks.length });

    const combined: BulkAcquisitionResult = { added: 0, skipped: 0, errors: [] };
    try {
      for (let i = 0; i < chunks.length; i++) {
        // 18 Dec 2026 fix: previously this call had no try/catch, so a
        // network hiccup or server error left the button stuck on
        // "Uploading..." forever (setPending(false) was never reached,
        // since an exception skips every line after the await). Now any
        // failure is caught, surfaced as a toast, and the button always
        // comes back to "Upload" — and, with chunking, batches already
        // done before the failure are not lost or re-sent.
        const res = await bulkCreateAcquisitionContactsAction(chunks[i]);
        combined.added += res.added;
        combined.skipped += res.skipped;
        combined.errors.push(...res.errors);
        setProgress({ done: i + 1, total: chunks.length });
        setResult({ ...combined });
      }

      if (combined.added > 0) {
        toast.success(`${combined.added} contact(s) add ho gaye (status: Daily Data)`);
        router.refresh();
      }
      if (combined.skipped > 0) {
        toast.error(`${combined.skipped} row skip hui — neeche details dekhein`);
      }
      if (combined.added === 0 && combined.skipped === 0 && combined.errors.length > 0) {
        toast.error(combined.errors[0]);
      }
    } catch (err) {
      toast.error(
        `Upload beech mein ruk gaya (network ya server error) — ${combined.added} contact(s) already add ho chuke hain, baaki dobara try karein.`
      );
      combined.errors.push(String(err instanceof Error ? err.message : err));
      setResult({ ...combined });
      if (combined.added > 0) router.refresh();
    } finally {
      setPending(false);
      setProgress(null);
    }
  }

  return (
    <Dialog
      open={open}
      onOpenChange={(v) => {
        setOpen(v);
        if (!v) {
          setText("");
          setResult(null);
        }
      }}
    >
      <DialogTrigger asChild>
        <Button size="sm" variant="outline">
          <UploadCloud className="h-4 w-4" /> Bulk Upload
        </Button>
      </DialogTrigger>
      <DialogContent className="sm:max-w-xl">
        <DialogHeader>
          <DialogTitle>Bulk Upload Acquisition Contacts</DialogTitle>
        </DialogHeader>

        <div className="flex flex-col gap-3">
          <div className="rounded-md bg-gray-50 p-3 text-sm text-gray-600">
            <p className="mb-2">Apne Excel/Google Sheet data se owner leads ek saath upload karne ke liye:</p>
            <ol className="list-decimal pl-5 space-y-1">
              <li>Niche &quot;Copy Sample Format&quot; dabayein aur Excel/Sheet mein paste karein</li>
              <li>Apna data usi format mein bharein (ya apni Excel sheet se seedha data select karein)</li>
              <li>
                Pura data (header row sahit) copy karke niche box mein paste karein — ya .csv file bana kar
                upload karein
              </li>
              <li>&quot;Upload&quot; dabayein</li>
            </ol>
          </div>

          <div className="flex flex-wrap gap-2">
            <Button type="button" size="sm" variant="outline" onClick={handleCopySample}>
              <ClipboardCopy className="h-4 w-4" /> Copy Sample Format
            </Button>
            <Button type="button" size="sm" variant="outline" onClick={() => fileInputRef.current?.click()}>
              <UploadCloud className="h-4 w-4" /> .csv File Chunein
            </Button>
            <input
              ref={fileInputRef}
              type="file"
              accept=".csv,text/csv,text/plain"
              className="hidden"
              onChange={handleFilePick}
            />
          </div>

          <Textarea
            value={text}
            onChange={(e) => setText(e.target.value)}
            placeholder={SAMPLE}
            className="min-h-[160px] font-mono text-xs"
          />
          <p className="text-xs text-gray-500">
            Columns: owner_name, phone, property_type, society_name, flat_no, floor, road,
            property_description, locality, pincode, bhk, sqft, price_text, remarks — sirf phone zaroori hai,
            baaki optional hain. Naye contacts &quot;Daily Data&quot; status se shuru honge (5 din baad khud
            &quot;New Data&quot; mein chale jayenge agar koi action nahi hua). Bade files (sainkdo/hazaro rows)
            bhi chalega — system khud 400-400 ke batch mein upload karega. Pehle se CRM mein maujood phone
            number automatically skip ho jayenge, repeat add nahi honge.
          </p>

          {result && (
            <div className="rounded-md border p-3 text-sm">
              <p className="font-medium text-green-700">{result.added} contact(s) add ho gaye</p>
              {result.errors.length > 0 && (
                <div className="mt-2 max-h-32 overflow-y-auto">
                  <p className="font-medium text-red-600">{result.skipped} skip hui:</p>
                  <ul className="list-disc pl-5 text-red-600">
                    {result.errors.slice(0, 20).map((e, i) => (
                      <li key={i}>{e}</li>
                    ))}
                  </ul>
                </div>
              )}
            </div>
          )}
        </div>

        <DialogFooter>
          <Button type="button" onClick={handleUpload} disabled={pending || !text.trim()}>
            {pending
              ? progress
                ? `Uploading batch ${progress.done}/${progress.total}...`
                : "Uploading..."
              : "Upload"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
