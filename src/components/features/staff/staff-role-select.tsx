"use client";

import { useTransition } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { Select, SelectTrigger, SelectValue, SelectContent, SelectItem } from "@/components/ui/select";
import { updateStaffRoleAction } from "@/app/(app)/staff/actions";
import type { StaffRole } from "@/types/database";
import { STAFF_ROLES } from "@/lib/validation/staff";

export function StaffRoleSelect({ staffId, role }: { staffId: string; role: StaffRole }) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();

  function onChange(value: string) {
    startTransition(async () => {
      const result = await updateStaffRoleAction(staffId, value as StaffRole);
      if (result?.error) {
        toast.error("Update fail hua: " + result.error);
        return;
      }
      router.refresh();
    });
  }

  return (
    <Select value={role} onValueChange={onChange} disabled={pending}>
      <SelectTrigger className="h-8 w-36 text-xs">
        <SelectValue />
      </SelectTrigger>
      <SelectContent>
        {STAFF_ROLES.map((r) => (
          <SelectItem key={r} value={r} className="capitalize">
            {r.replace("_", " ")}
          </SelectItem>
        ))}
      </SelectContent>
    </Select>
  );
}
