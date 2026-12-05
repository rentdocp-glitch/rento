import { createClient } from "@/lib/supabase/server";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { formatINR } from "@/lib/utils";
import { ExportCsvButton } from "@/components/features/reports/export-csv-button";
import { exportAgreementsCSV, exportCustomersCSV, exportPaymentsCSV } from "./actions";

export const dynamic = "force-dynamic";

export default async function ReportsPage() {
  const supabase = await createClient();

  const monthStart = new Date();
  monthStart.setDate(1);
  const monthStartISO = monthStart.toISOString().slice(0, 10);

  const [customers, agreements, activeAgreements, monthPayments] = await Promise.all([
    supabase.from("customers").select("id", { count: "exact", head: true }).is("archived_at", null),
    supabase.from("agreements").select("id", { count: "exact", head: true }),
    supabase
      .from("agreements")
      .select("id", { count: "exact", head: true })
      .not("status", "in", "(Agreement Completed,Document Delivered,Cancelled)"),
    supabase.from("payments").select("amount").gte("payment_date", monthStartISO),
  ]);

  const monthTotal = (monthPayments.data || []).reduce((sum, p) => sum + Number(p.amount || 0), 0);

  return (
    <div className="flex flex-col gap-4">
      <div>
        <h1 className="text-xl font-semibold">Reports</h1>
        <p className="text-sm text-gray-500">Business summary aur CSV exports.</p>
      </div>

      <div className="grid grid-cols-2 gap-4 sm:grid-cols-4">
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-gray-500">Total Customers</p>
            <p className="mt-1 text-2xl font-semibold">{customers.count || 0}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-gray-500">Total Agreements</p>
            <p className="mt-1 text-2xl font-semibold">{agreements.count || 0}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-gray-500">Active Agreements</p>
            <p className="mt-1 text-2xl font-semibold">{activeAgreements.count || 0}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-gray-500">This Month&apos;s Collections</p>
            <p className="mt-1 text-2xl font-semibold">{formatINR(monthTotal)}</p>
          </CardContent>
        </Card>
      </div>

      <Card>
        <CardHeader>
          <CardTitle className="text-base">CSV Exports</CardTitle>
        </CardHeader>
        <CardContent className="flex flex-wrap gap-3">
          <ExportCsvButton
            label="Customers"
            filename="customers.csv"
            action={exportCustomersCSV}
          />
          <ExportCsvButton
            label="Agreements"
            filename="agreements.csv"
            action={exportAgreementsCSV}
          />
          <ExportCsvButton label="Payments" filename="payments.csv" action={exportPaymentsCSV} />
        </CardContent>
      </Card>
    </div>
  );
}
