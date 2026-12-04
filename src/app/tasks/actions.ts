"use server";

import { createClient } from "@/lib/supabase/server";
import { taskSchema } from "@/lib/validation/task";
import { revalidatePath } from "next/cache";
import type { TaskStatusT } from "@/types/database";

export interface TaskActionResult {
  success?: boolean;
  error?: string;
}

export async function createTaskAction(formData: FormData): Promise<TaskActionResult> {
  const raw = Object.fromEntries(formData.entries());
  const parsed = taskSchema.safeParse(raw);

  if (!parsed.success) {
    return { error: parsed.error.issues[0]?.message || "Form data galat hai." };
  }

  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { error } = await supabase.from("tasks").insert({
    title: parsed.data.title,
    due_date: parsed.data.due_date || null,
    priority: parsed.data.priority,
    assigned_to: parsed.data.assigned_to || user?.id || null,
    status: "open",
  });

  if (error) {
    return { error: "Save fail hua: " + error.message };
  }

  revalidatePath("/tasks");
  revalidatePath("/dashboard");
  return { success: true };
}

export async function updateTaskStatusAction(taskId: string, status: TaskStatusT) {
  const supabase = await createClient();
  const { error } = await supabase.from("tasks").update({ status }).eq("id", taskId);
  if (error) return { error: error.message };
  revalidatePath("/tasks");
  revalidatePath("/dashboard");
  return { success: true };
}
