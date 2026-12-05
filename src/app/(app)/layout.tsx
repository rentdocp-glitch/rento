import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { Sidebar } from "@/components/layout/sidebar";

export default async function DashboardLayout({ children }: { children: React.ReactNode }) {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  if (!user) redirect("/login");

  const { data: profile } = await supabase
    .from("profiles")
    .select("full_name, role, active")
    .eq("id", user.id)
    .maybeSingle();

  if (!profile) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-slate-50 px-4">
        <div className="max-w-md rounded-xl border border-amber-200 bg-amber-50 p-6 text-center">
          <p className="font-semibold text-amber-900">Account setup pending</p>
          <p className="mt-2 text-sm text-amber-800">
            Aapka login ho gaya hai, lekin staff profile abhi set nahi hua. Super Admin se
            contact karein taaki aapko role assign kiya ja sake.
          </p>
        </div>
      </div>
    );
  }

  if (!profile.active) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-slate-50 px-4">
        <div className="max-w-md rounded-xl border border-red-200 bg-red-50 p-6 text-center">
          <p className="font-semibold text-red-900">Account inactive</p>
          <p className="mt-2 text-sm text-red-800">
            Yeh account filhaal inactive hai. Super Admin se contact karein.
          </p>
        </div>
      </div>
    );
  }

  return (
    <div className="flex h-screen w-full flex-col overflow-hidden md:flex-row">
      <Sidebar role={profile.role} fullName={profile.full_name} />
      <main className="flex-1 overflow-y-auto bg-slate-50 p-4 md:p-6">{children}</main>
    </div>
  );
}
