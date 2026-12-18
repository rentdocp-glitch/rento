"use client";

import { useState, useTransition } from "react";
import { toast } from "sonner";
import {
  Table,
  TableHeader,
  TableBody,
  TableRow,
  TableHead,
  TableCell,
} from "@/components/ui/table";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import { formatDateDMY } from "@/lib/utils";
import type { AcquisitionStatus } from "@/types/database";
import { sendWhatsappTemplateAction } from "@/app/(app)/acquisition/actions";
import { MessageCircle } from "lucide-react";

// Both templates the Edge Function (ALLOWED_TEMPLATES in
// supabase/functions/whatsapp-send-template/index.ts) is allowed to send —
// same two the mobile app's Acquisition screen already lets staff pick
// between. 18 Dec 2026: owner asked for the cheaper Utility template to be
// the default here too (web CRM had been silently sending the pricier
// Marketing one with no way to change it), so a ~5x-10x cheaper send is the
// default and Marketing needs a deliberate switch.
const TEMPLATE_OPTIONS: { value: string; label: string }[] = [
  { value: "rent_agreement_service_info_v4_mr", label: "Rent Agreement Reminder (Utility — sasta)" },
  { value: "flat_rented_check_mr", label: "Flat Rented? (Marketing — mehenga)" },
];
const DEFAULT_TEMPLATE = "rent_agreement_service_info_v4_mr";

type ContactRow = {
  id: string;
  owner_name: string | null;
  phone: string | null;
  locality: string | null;
  property_description: string | null;
  acquisition_status: AcquisitionStatus;
  import_source: string | null;
  created_at: string;
};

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

// Statuses it still makes sense to send the "has this been rented?" template
// to — skip contacts already past outreach (Campaign Sent onward) in the UI
// itself, so staff don't accidentally re-send to someone who already replied.
const SENDABLE_STATUSES: AcquisitionStatus[] = ["Daily Data", "New Data"];

export function AcquisitionTable({ contacts }: { contacts: ContactRow[] }) {
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [template, setTemplate] = useState<string>(DEFAULT_TEMPLATE);
  const [isPending, startTransition] = useTransition();

  const sendableIds = contacts.filter((c) => SENDABLE_STATUSES.includes(c.acquisition_status)).map((c) => c.id);

  function toggle(id: string) {
    setSelected((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  }

  function toggleAll() {
    setSelected((prev) => (prev.size === sendableIds.length ? new Set() : new Set(sendableIds)));
  }

  function handleSend() {
    const ids = Array.from(selected);
    if (ids.length === 0) {
      toast.error("Pehle kam se kam ek contact select karein.");
      return;
    }
    startTransition(async () => {
      const result = await sendWhatsappTemplateAction(ids, template);
      if (result.error) {
        toast.error(result.error);
        return;
      }
      toast.success(
        `Template bhej diya: ${result.sent} sent, ${result.failed} failed, ${result.skipped} skipped.`
      );
      setSelected(new Set());
    });
  }

  return (
    <div className="flex flex-col gap-3">
      <div className="flex items-center justify-between gap-3">
        <p className="text-xs text-gray-500">
          {selected.size > 0 ? `${selected.size} selected` : "Template bhejne ke liye contacts select karein"}
        </p>
        <div className="flex items-center gap-2">
          <Select value={template} onValueChange={setTemplate}>
            <SelectTrigger className="h-9 w-[270px] text-xs">
              <SelectValue placeholder="Template chunein" />
            </SelectTrigger>
            <SelectContent>
              {TEMPLATE_OPTIONS.map((opt) => (
                <SelectItem key={opt.value} value={opt.value}>
                  {opt.label}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
          <Button size="sm" onClick={handleSend} disabled={selected.size === 0 || isPending}>
            <MessageCircle className="mr-1.5 h-4 w-4" />
            {isPending ? "Sending..." : `Send WhatsApp Template (${selected.size})`}
          </Button>
        </div>
      </div>

      <Table>
        <TableHeader>
          <TableRow>
            <TableHead className="w-10">
              <Checkbox
                checked={sendableIds.length > 0 && selected.size === sendableIds.length}
                onCheckedChange={toggleAll}
                aria-label="Select all sendable contacts"
              />
            </TableHead>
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
          {contacts.map((c) => {
            const sendable = SENDABLE_STATUSES.includes(c.acquisition_status);
            return (
              <TableRow key={c.id}>
                <TableCell>
                  {sendable && (
                    <Checkbox
                      checked={selected.has(c.id)}
                      onCheckedChange={() => toggle(c.id)}
                      aria-label={`Select ${c.owner_name || c.phone}`}
                    />
                  )}
                </TableCell>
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
            );
          })}
          {contacts.length === 0 && (
            <TableRow>
              <TableCell colSpan={8} className="py-8 text-center text-sm text-gray-500">
                Koi acquisition contact nahi mila. Upar &quot;Bulk Upload&quot; se Excel/Sheet data upload karein.
              </TableCell>
            </TableRow>
          )}
        </TableBody>
      </Table>
    </div>
  );
}
