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
import { bulkCreateLeadsAction, type BulkLeadRow, type BulkLeadResult } from "@/app/(app)/leads/actions";
import { UploadCloud, ClipboardCopy } from "lucide-react";

const SAMPLE = `Name,Mobile,Type,Source,Follow-up Date,Remarks
Rajesh Sharma,9876543210,owner,Facebook,2026-12-15,2BHK Narhe mein
Priya Patil,9123456780,tenant,Referral,,Baner mein flat chahiye`;

function detectDelimiter(firstLine: string): string {
  if (firstLine.includes("\t")) return "\t";
  return ",";
}

function splitCsvLine(line: string, delimiter: string): string[] {
  // Minimal CSV splitter: handles simple quoted fields, enough for Excel/Sheets paste.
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

function parseRows(raw: string): BulkLeadRow[] {
  const lines = raw
    .split(/\r\n|\r|\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0);
  if (lines.length === 0) return [];

  const delimiter = detectDelimiter(lines[0]);

  // Detect and skip a header row (Name/Mobile style first cell).
  let startIdx = 0;
  const firstCells = splitCsvLine(lines[0], delimiter).map((c) => c.toLowerCase());
  if (firstCells[0]?.includes("name") || firstCells[1]?.includes("mobile")) {
    startIdx = 1;
  }

  const rows: BulkLeadRow[] = [];
  for (let i = startIdx; i < lines.length; i++) {
    const cells = splitCsvLine(lines[i], delimiter);
    if (cells.length === 0 || !cells[0]) continue;
    rows.push({
      customer_name: cells[0] || "",
      customer_mobile: (cells[1] || "").replace(/\D/g, "").slice(-10),
      lead_type: (cells[2] || "tenant").toLowerCase(),
      source: cells[3] || "",
      followup_date: cells[4] || "",
      remarks: cells[5] || "",
    });
  }
  return rows;
}

export function LeadBulkUploadDialog() {
  const router = useRouter();
  const fileInputRef = useRef<HTMLInputElement>(null);
  const [open, setOpen] = useState(false);
  const [text, setText] = useState("");
  const [pending, setPending] = useState(false);
  const [result, setResult] = useState<BulkLeadResult | null>(null);

  function handleCopySample() {
    navigator.clipboard
      .writeText(SAMPLE)
      .then(() => toast.success("Sample format copy ho gaya — ab Excel/Sheets mein paste karein"))
      .catch(() => toast.error("Copy nahi ho paya, sample neeche se manually copy karein"));
  }

  function handleFilePick(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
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
      toast.error("Koi valid row nahi mila. Sample format jaisa data paste/upload karein.");
      return;
    }
    setPending(true);
    setResult(null);
    const res = await bulkCreateLeadsAction(rows);
    setPending(false);
    setResult(res);

    if (res.added > 0) {
      toast.success(`${res.added} lead(s) add ho gaye`);
      router.refresh();
    }
    if (res.skipped > 0) {
      toast.error(`${res.skipped} row skip hui — neeche details dekhein`);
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
          <DialogTitle>Bulk Upload Leads</DialogTitle>
        </DialogHeader>

        <div className="flex flex-col gap-3">
          <div className="rounded-md bg-gray-50 p-3 text-sm text-gray-600">
            <p className="mb-2">
              Excel ya Google Sheet se leads ek saath upload karne ke liye:
            </p>
            <ol className="list-decimal pl-5 space-y-1">
              <li>Niche &quot;Copy Sample Format&quot; dabayein</li>
              <li>Excel/Google Sheet mein paste karein, apna data bharein</li>
              <li>Pura data wapas copy karke niche box mein paste karein (ya .csv file upload karein)</li>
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
            className="min-h-[160px]"
          />
          <p className="text-xs text-gray-500">
            Columns: Name, Mobile, Type (owner/tenant), Source, Follow-up Date (optional), Remarks (optional)
          </p>

          {result && (
            <div className="rounded-md border p-3 text-sm">
              <p className="font-medium text-green-700">{result.added} lead(s) add ho gaye</p>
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
            {pending ? "Uploading..." : "Upload"}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
