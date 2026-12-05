"use client";

import { useTransition } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { Select, SelectTrigger, SelectValue, SelectContent, SelectItem } from "@/components/ui/select";
import { updateAgreementStatusAction } from "@/app/(app)/agreements/actions";
import type { AgreementStatus } from "@/types/database";
import { AGREEMENT_STATUSES } from "@/lib/validation/agreement";

export function AgreementStatusSelect({
  agreementId,
  status,
}: {
  agreementId: string;
  status: AgreementStatus;
}) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();

  function onChange(value: string) {
    startTransition(async () => {
      const result = await updateAgreementStatusAction(agreementId, value as AgreementStatus);
      if (result?.error) {
        toast.error("Update fail hua: " + result.error);
        return;
      }
      router.refresh();
    });
  }

  return (
    <Select value={status} onValueChange={onChange} disabled={pending}>
      <SelectTrigger className="h-8 w-48 text-xs">
        <SelectValue />
      </SelectTrigger>
      <SelectContent>
        {AGREEMENT_STATUSES.map((s) => (
          <SelectItem key={s} value={s}>
            {s}
          </SelectItem>
        ))}
      </SelectContent>
    </Select>
  );
}
