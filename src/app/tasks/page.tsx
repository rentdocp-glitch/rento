import { createClient } from "@/lib/supabase/server";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import {
  Table,
  TableHeader,
  TableBody,
  TableRow,
  TableHead,
  TableCell,
} from "@/components/ui/table";
import { TaskFormDialog, type StaffOption } from "@/components/features/tasks/task-form-dialog";
import { TaskStatusSelect } from "@/components/features/tasks/task-status-select";
import { formatDateDMY } from "@/lib/utils";

export const dynamic = "force-dynamic";

export default async function TasksPage() {
  const supabase = await createClient();

  const { data: tasks, error } = await supabase
    .from("tasks")
    .select("id, title, due_date, priority, status, profiles(full_name)")
    .order("due_date", { ascending: true, nullsFirst: false })
    .limit(200);

  const { data: staffRows } = await supabase
    .from("profiles")
    .select("id, full_name")
    .eq("active", true)
    .order("full_name");

  const staff: StaffOption[] = staffRows || [];

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Tasks</h1>
          <p className="text-sm text-gray-500">Follow-ups aur to-dos ek jagah.</p>
        </div>
        <TaskFormDialog staff={staff} />
      </div>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Task</TableHead>
                <TableHead>Assigned To</TableHead>
                <TableHead>Due Date</TableHead>
                <TableHead>Priority</TableHead>
                <TableHead>Status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(tasks || []).map((task) => (
                <TableRow key={task.id}>
                  <TableCell className="font-medium">{task.title}</TableCell>
                  <TableCell>{task.profiles?.full_name || "—"}</TableCell>
                  <TableCell>{formatDateDMY(task.due_date)}</TableCell>
                  <TableCell>
                    <Badge
                      variant={
                        task.priority === "urgent" || task.priority === "high"
                          ? "destructive"
                          : "secondary"
                      }
                      className="capitalize"
                    >
                      {task.priority}
                    </Badge>
                  </TableCell>
                  <TableCell>
                    <TaskStatusSelect taskId={task.id} status={task.status} />
                  </TableCell>
                </TableRow>
              ))}
              {(!tasks || tasks.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={5} className="py-8 text-center text-sm text-gray-500">
                    Koi task nahi hai.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>
    </div>
  );
}
