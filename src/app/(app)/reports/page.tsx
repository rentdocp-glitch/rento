import { Card, CardContent } from "@/components/ui/card";
import { BarChart3 } from "lucide-react";

export default function ReportsPage() {
  return (
    <div className="flex flex-col gap-4">
      <div>
        <h1 className="text-xl font-semibold">Reports</h1>
        <p className="text-sm text-gray-500">Business reports aur exports.</p>
      </div>

      <Card>
        <CardContent className="flex flex-col items-center gap-2 p-10 text-center">
          <BarChart3 className="h-8 w-8 text-gray-300" />
          <p className="font-medium text-gray-700">Reports jald aayenge</p>
          <p className="max-w-sm text-sm text-gray-500">
            Ye module abhi banaya nahi gaya hai. Customers, Agreements, Payments aur Collections
            ke reports yahan CSV/Excel export ke saath milenge.
          </p>
        </CardContent>
      </Card>
    </div>
  );
}
