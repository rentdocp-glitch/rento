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
import { CustomerFormDialog } from "@/components/features/customers/customer-form-dialog";
import { Input } from "@/components/ui/input";
import Link from "next/link";

export const dynamic = "force-dynamic";

export default async function CustomersPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string }>;
}) {
  const { q } = await searchParams;
  const supabase = await createClient();

  let query = supabase
    .from("customers")
    .select("id, full_name, mobile, customer_type, locality, created_at")
    .is("archived_at", null)
    .order("created_at", { ascending: false })
    .limit(100);

  if (q) {
    query = query.or(`full_name.ilike.%${q}%,mobile.ilike.%${q}%,locality.ilike.%${q}%`);
  }

  const { data: customers, error } = await query;

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Customers</h1>
          <p className="text-sm text-gray-500">Owners aur tenants ki master list.</p>
        </div>
        <CustomerFormDialog />
      </div>

      <form className="max-w-sm">
        <Input name="q" placeholder="Search by name, mobile ya locality" defaultValue={q} />
      </form>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Name</TableHead>
                <TableHead>Mobile</TableHead>
                <TableHead>Type</TableHead>
                <TableHead>Locality</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(customers || []).map((c) => (
                <TableRow key={c.id}>
                  <TableCell>
                    <Link href={`/customers/${c.id}`} className="font-medium hover:underline">
                      {c.full_name}
                    </Link>
                  </TableCell>
                  <TableCell>{c.mobile}</TableCell>
                  <TableCell>
                    <Badge variant="secondary" className="capitalize">
                      {c.customer_type}
                    </Badge>
                  </TableCell>
                  <TableCell>{c.locality || "—"}</TableCell>
                </TableRow>
              ))}
              {(!customers || customers.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={4} className="py-8 text-center text-sm text-gray-500">
                    Koi customer nahi mila.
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
