import { createClient } from "@/lib/supabase/server";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { formatDateDMY, formatINR } from "@/lib/utils";
import Link from "next/link";
import { DashboardRefresher } from "@/components/dashboard/dashboard-refresher";

export const dynamic = "force-dynamic";

async function getDashboardData() {
  const supabase = await createClient();

  const today = new Date().toISOString().slice(0, 10);
  const in30 = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
  const monthStart = new Date();
  monthStart.setDate(1);
  const monthStartISO = monthStart.toISOString().slice(0, 10);

  const [
    totalCustomers,
    activeLeads,
    openAgreements,
    expiringAgreements,
    openTasks,
    monthPayments,
    recentLeads,
    upcomingTasks,
  ] = await Promise.all([
    supabase.from("customers").select("id", { count: "exact", head: true }),
    supabase
      .from("leads")
      .select("id", { count: "exact", head: true })
      .not("status", "in", "(Converted,Closed,Not Interested)"),
    supabase
      .from("agreements")
      .select("id", { count: "exact", head: true })
      .not("status", "in", "(Agreement Completed,Document Delivered,Cancelled)"),
    supabase
      .from("agreements")
      .select("id", { count: "exact", head: true })
      .gte("end_date", today)
      .lte("end_date", in30),
    supabase
      .from("tasks")
      .select("id", { count: "exact", head: true })
      .not("status", "in", "(done,cancelled)"),
    supabase.from("payments").select("amount").gte("payment_date", monthStartISO),
    supabase
      .from("leads")
      .select("id, lead_type, status, created_at, customers(full_name)")
      .order("created_at", { ascending: false })
      .limit(6),
    supabase
      .from("tasks")
      .select("id, title, due_date, priority")
      .not("status", "in", "(done,cancelled)")
      .order("due_date", { ascending: true })
      .limit(6),
  ]);

  const monthTotal = (monthPayments.data || []).reduce(
    (sum, p) => sum + Number(p.amount || 0),
    0
  );

  return {
    totalCustomers: totalCustomers.count || 0,
    activeLeads: activeLeads.count || 0,
    openAgreements: openAgreements.count || 0,
    expiringAgreements: expiringAgreements.count || 0,
    openTasks: openTasks.count || 0,
    monthTotal,
    recentLeads: recentLeads.data || [],
    upcomingTasks: upcomingTasks.data || [],
  };
}

export default async function DashboardPage() {
  const data = await getDashboardData();

  const stats = [
    { label: "Total Customers", value: data.totalCustomers, href: "/customers" },
    { label: "Active Leads", value: data.activeLeads, href: "/leads" },
    { label: "Open Agreements", value: data.openAgreements, href: "/agreements" },
    {
      label: "Expiring in 30 days",
      value: data.expiringAgreements,
      href: "/agreements?filter=expiring",
    },
    { label: "Open Tasks", value: data.openTasks, href: "/tasks" },
    { label: "This Month's Collections", value: formatINR(data.monthTotal), href: "/payments" },
  ];

  return (
    <div className="flex flex-col gap-6">
      <DashboardRefresher />
      <div>
        <h1 className="text-xl font-semibold">Dashboard</h1>
        <p className="text-sm text-gray-500">Live snapshot of your business, right now.</p>
      </div>

      <div className="grid grid-cols-2 gap-4 md:grid-cols-3 lg:grid-cols-6">
        {stats.map((s) => (
          <Link key={s.label} href={s.href}>
            <Card className="h-full transition-shadow hover:shadow-md">
              <CardContent className="p-4">
                <p className="text-xs text-gray-500">{s.label}</p>
                <p className="mt-1 text-2xl font-semibold">{s.value}</p>
              </CardContent>
            </Card>
          </Link>
        ))}
      </div>

      <div className="grid gap-4 lg:grid-cols-2">
        <Card>
          <CardHeader>
            <CardTitle>Recent Leads</CardTitle>
          </CardHeader>
          <CardContent className="flex flex-col gap-3">
            {data.recentLeads.length === 0 && (
              <p className="text-sm text-gray-500">Koi lead abhi tak nahi hai.</p>
            )}
            {data.recentLeads.map((lead) => (
              <div key={lead.id} className="flex items-center justify-between text-sm">
                <div>
                  <p className="font-medium">{lead.customers?.full_name || "—"}</p>
                  <p className="text-xs text-gray-500 capitalize">
                    {lead.lead_type} · {formatDateDMY(lead.created_at)}
                  </p>
                </div>
                <Badge variant="secondary">{lead.status}</Badge>
              </div>
            ))}
          </CardContent>
        </Card>

        <Card>
          <CardHeader>
            <CardTitle>Upcoming Tasks</CardTitle>
          </CardHeader>
          <CardContent className="flex flex-col gap-3">
            {data.upcomingTasks.length === 0 && (
              <p className="text-sm text-gray-500">Koi open task nahi hai.</p>
            )}
            {data.upcomingTasks.map((task) => (
              <div key={task.id} className="flex items-center justify-between text-sm">
                <p className="font-medium">{task.title}</p>
                <div className="flex items-center gap-2">
                  <span className="text-xs text-gray-500">{formatDateDMY(task.due_date)}</span>
                  <Badge
                    variant={
                      task.priority === "urgent" || task.priority === "high"
                        ? "destructive"
                        : "secondary"
                    }
                  >
                    {task.priority}
                  </Badge>
                </div>
              </div>
            ))}
          </CardContent>
        </Card>
      </div>
    </div>
  );
}
