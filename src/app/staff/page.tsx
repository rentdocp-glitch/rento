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
import { StaffFormDialog } from "@/components/features/staff/staff-form-dialog";
import { StaffRoleSelect } from "@/components/features/staff/staff-role-select";
import { StaffActiveSelect } from "@/components/features/staff/staff-active-select";

export const dynamic = "force-dynamic";

export default async function StaffPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { data: me } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user?.id || "")
    .maybeSingle();

  const canManage = me && ["super_admin", "manager"].includes(me.role);

  if (!canManage) {
    return (
      <div className="rounded-xl border border-amber-200 bg-amber-50 p-6 text-center">
        <p className="font-semibold text-amber-900">Access restricted</p>
        <p className="mt-1 text-sm text-amber-800">
          Staff management sirf Super Admin ya Manager ke liye hai.
        </p>
      </div>
    );
  }

  const { data: staff, error } = await supabase
    .from("profiles")
    .select("id, full_name, email, phone, role, active, created_at")
    .order("created_at", { ascending: false });

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Staff</h1>
          <p className="text-sm text-gray-500">Team members aur unki roles.</p>
        </div>
        <StaffFormDialog />
      </div>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Name</TableHead>
                <TableHead>Email</TableHead>
                <TableHead>Mobile</TableHead>
                <TableHead>Role</TableHead>
                <TableHead>Status</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(staff || []).map((s) => (
                <TableRow key={s.id}>
                  <TableCell className="font-medium">
                    {s.full_name}
                    {s.id === user?.id && (
                      <Badge variant="secondary" className="ml-2 text-[10px]">
                        You
                      </Badge>
                    )}
                  </TableCell>
                  <TableCell>{s.email}</TableCell>
                  <TableCell>{s.phone || "—"}</TableCell>
                  <TableCell>
                    <StaffRoleSelect staffId={s.id} role={s.role} />
                  </TableCell>
                  <TableCell>
                    <StaffActiveSelect staffId={s.id} active={s.active} />
                  </TableCell>
                </TableRow>
              ))}
              {(!staff || staff.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={5} className="py-8 text-center text-sm text-gray-500">
                    Koi staff record nahi mila.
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
