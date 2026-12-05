"use client";

import { useTransition } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { Select, SelectTrigger, SelectValue, SelectContent, SelectItem } from "@/components/ui/select";
import { updateLeadAssignmentAction } from "@/app/(app)/leads/actions";

export interface StaffOption {
  id: string;
  full_name: string;
}

export function LeadAssignSelect({
  leadId,
  assignedTo,
  staff,
}: {
  leadId: string;
  assignedTo: string | null;
  staff: StaffOption[];
}) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();

  function onChange(value: string) {
    startTransition(async () => {
      const result = await updateLeadAssignmentAction(leadId, value === "unassigned" ? null : value);
      if (result?.error) {
        toast.error("Assign fail hua: " + result.error);
        return;
      }
      router.refresh();
    });
  }

  return (
    <Select value={assignedTo || "unassigned"} onValueChange={onChange} disabled={pending}>
      <SelectTrigger className="h-8 w-36 text-xs">
        <SelectValue />
      </SelectTrigger>
      <SelectContent>
        <SelectItem value="unassigned">Unassigned</SelectItem>
        {staff.map((s) => (
          <SelectItem key={s.id} value={s.id}>
            {s.full_name}
          </SelectItem>
        ))}
      </SelectContent>
    </Select>
  );
}
