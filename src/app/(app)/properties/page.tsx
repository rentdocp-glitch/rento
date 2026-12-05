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
import { PropertyFormDialog, type ExistingProperty } from "@/components/features/properties/property-form-dialog";
import { Input } from "@/components/ui/input";
import { formatINR } from "@/lib/utils";

export const dynamic = "force-dynamic";

export default async function PropertiesPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string }>;
}) {
  const { q } = await searchParams;
  const supabase = await createClient();

  let query = supabase
    .from("properties")
    .select(
      "id, society_name, flat_number, locality, property_type, monthly_rent, deposit, full_address, city, pincode, furnishing_status, property_status, customers(full_name, mobile)"
    )
    .order("created_at", { ascending: false })
    .limit(100);

  if (q) {
    query = query.or(`society_name.ilike.%${q}%,locality.ilike.%${q}%`);
  }

  const { data: properties, error } = await query;

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-xl font-semibold">Properties</h1>
          <p className="text-sm text-gray-500">Rent par diye jaane wale flats/units.</p>
        </div>
        <PropertyFormDialog />
      </div>

      <form className="max-w-sm">
        <Input name="q" placeholder="Search by society ya locality" defaultValue={q} />
      </form>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Society / Flat</TableHead>
                <TableHead>Locality</TableHead>
                <TableHead>Owner</TableHead>
                <TableHead>Rent</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Actions</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(properties || []).map((p) => {
                const existing: ExistingProperty = {
                  id: p.id,
                  society_name: p.society_name,
                  flat_number: p.flat_number,
                  locality: p.locality,
                  property_type: p.property_type,
                  monthly_rent: p.monthly_rent,
                  deposit: p.deposit,
                  full_address: p.full_address,
                  city: p.city,
                  pincode: p.pincode,
                  furnishing_status: p.furnishing_status,
                  property_status: p.property_status,
                  ownerMobile: p.customers?.mobile || "",
                };
                return (
                  <TableRow key={p.id}>
                    <TableCell>
                      <p className="font-medium">{p.society_name}</p>
                      <p className="text-xs text-gray-500">
                        {p.flat_number ? `Flat ${p.flat_number}` : ""} {p.property_type || ""}
                      </p>
                    </TableCell>
                    <TableCell>{p.locality}</TableCell>
                    <TableCell>
                      {p.customers?.full_name || "—"}
                      {p.customers?.mobile ? (
                        <span className="block text-xs text-gray-500">{p.customers.mobile}</span>
                      ) : null}
                    </TableCell>
                    <TableCell>{formatINR(p.monthly_rent)}</TableCell>
                    <TableCell>
                      <Badge variant="secondary" className="capitalize">
                        {p.property_status}
                      </Badge>
                    </TableCell>
                    <TableCell>
                      <PropertyFormDialog property={existing} />
                    </TableCell>
                  </TableRow>
                );
              })}
              {(!properties || properties.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={6} className="py-8 text-center text-sm text-gray-500">
                    Koi property nahi mili.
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
