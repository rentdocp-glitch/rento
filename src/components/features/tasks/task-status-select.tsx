"use client";

import { useTransition } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { Select, SelectTrigger, SelectValue, SelectContent, SelectItem } from "@/components/ui/select";
import { updateTaskStatusAction } from "@/app/(app)/tasks/actions";
import type { TaskStatusT } from "@/types/database";
import { TASK_STATUSES } from "@/lib/validation/task";

export function TaskStatusSelect({ taskId, status }: { taskId: string; status: TaskStatusT }) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();

  function onChange(value: string) {
    startTransition(async () => {
      const result = await updateTaskStatusAction(taskId, value as TaskStatusT);
      if (result?.error) {
        toast.error("Update fail hua: " + result.error);
        return;
      }
      router.refresh();
    });
  }

  return (
    <Select value={status} onValueChange={onChange} disabled={pending}>
      <SelectTrigger className="h-8 w-36 text-xs">
        <SelectValue />
      </SelectTrigger>
      <SelectContent>
        {TASK_STATUSES.map((s) => (
          <SelectItem key={s} value={s} className="capitalize">
            {s.replace("_", " ")}
          </SelectItem>
        ))}
      </SelectContent>
    </Select>
  );
}
