import { z } from "zod";

export const taskSchema = z.object({
  title: z.string().min(2, "Task title daalein"),
  due_date: z.string().optional().or(z.literal("")),
  priority: z.enum(["low", "medium", "high", "urgent"]).default("medium"),
  assigned_to: z.string().optional().or(z.literal("")),
});

export type TaskFormValues = z.infer<typeof taskSchema>;

export const TASK_STATUSES = ["open", "in_progress", "done", "cancelled"] as const;
