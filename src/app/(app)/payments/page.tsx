import { createClient } from "@/lib/supabase/server";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Tabs, TabsList, TabsTrigger, TabsContent } from "@/components/ui/tabs";
import {
  Table,
  TableHeader,
  TableBody,
  TableRow,
  TableHead,
  TableCell,
} from "@/components/ui/table";
import { PaymentFormDialog, type AgreementOption } from "@/components/features/payments/payment-form-dialog";
import { ExpenseFormDialog } from "@/components/features/payments/expense-form-dialog";
import { formatDateDMY, formatINR } from "@/lib/utils";

export const dynamic = "force-dynamic";

export default async function PaymentsPage() {
  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();

  const { data: me } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user?.id || "")
    .maybeSingle();

  const canManage = me && ["super_admin", "manager", "accounts"].includes(me.role);

  if (!canManage) {
    return (
      <div className="rounded-xl border border-amber-200 bg-amber-50 p-6 text-center">
        <p className="font-semibold text-amber-900">Access restricted</p>
        <p className="mt-1 text-sm text-amber-800">
          Payments sirf Super Admin, Manager ya Accounts role ke liye hain.
        </p>
      </div>
    );
  }

  const { data: payments, error: paymentsError } = await supabase
    .from("payments")
    .select(
      "id, amount, payment_method, payment_status, payment_date, transaction_reference, agreements(agreement_number), customers(full_name)"
    )
    .order("payment_date", { ascending: false })
    .limit(150);

  const { data: expenses, error: expensesError } = await supabase
    .from("expenses")
    .select("id, category, description, amount, expense_date")
    .order("expense_date", { ascending: false })
    .limit(150);

  const { data: agreementRows } = await supabase
    .from("agreements")
    .select(
      "id, agreement_number, tenant:customers!agreements_tenant_id_fkey(full_name)"
    )
    .order("created_at", { ascending: false })
    .limit(300);

  const agreementOptions: AgreementOption[] = (agreementRows || []).map((a) => ({
    id: a.id,
    label: `${a.agreement_number || "—"} (${a.tenant?.full_name || "tenant"})`,
  }));

  const totalCollected = (payments || [])
    .filter((p) => p.payment_status === "paid")
    .reduce((sum, p) => sum + Number(p.amount || 0), 0);
  const totalExpenses = (expenses || []).reduce((sum, e) => sum + Number(e.amount || 0), 0);

  return (
    <div className="flex flex-col gap-4">
      <div>
        <h1 className="text-xl font-semibold">Payments &amp; Expenses</h1>
        <p className="text-sm text-gray-500">Service fee collections aur business expenses.</p>
      </div>

      <div className="grid grid-cols-2 gap-4 sm:grid-cols-2">
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-gray-500">Total Collected</p>
            <p className="mt-1 text-lg font-semibold text-green-700">
              {formatINR(totalCollected)}
            </p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-xs text-gray-500">Total Expenses</p>
            <p className="mt-1 text-lg font-semibold text-red-700">{formatINR(totalExpenses)}</p>
          </CardContent>
        </Card>
      </div>

      <Tabs defaultValue="payments">
        <TabsList>
          <TabsTrigger value="payments">Payments</TabsTrigger>
          <TabsTrigger value="expenses">Expenses</TabsTrigger>
        </TabsList>

        <TabsContent value="payments">
          <div className="mb-3 flex justify-end">
            <PaymentFormDialog agreements={agreementOptions} />
          </div>
          <Card>
            <CardContent className="p-0">
              {paymentsError && (
                <p className="p-4 text-sm text-red-600">{paymentsError.message}</p>
              )}
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Agreement</TableHead>
                    <TableHead>Tenant</TableHead>
                    <TableHead>Amount</TableHead>
                    <TableHead>Method</TableHead>
                    <TableHead>Date</TableHead>
                    <TableHead>Status</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {(payments || []).map((p) => (
                    <TableRow key={p.id}>
                      <TableCell className="font-medium">
                        {p.agreements?.agreement_number || "—"}
                      </TableCell>
                      <TableCell>{p.customers?.full_name || "—"}</TableCell>
                      <TableCell>{formatINR(p.amount)}</TableCell>
                      <TableCell className="capitalize">
                        {p.payment_method.replace("_", " ")}
                      </TableCell>
                      <TableCell>{formatDateDMY(p.payment_date)}</TableCell>
                      <TableCell>
                        <Badge
                          variant={p.payment_status === "paid" ? "default" : "secondary"}
                          className="capitalize"
                        >
                          {p.payment_status}
                        </Badge>
                      </TableCell>
                    </TableRow>
                  ))}
                  {(!payments || payments.length === 0) && !paymentsError && (
                    <TableRow>
                      <TableCell colSpan={6} className="py-8 text-center text-sm text-gray-500">
                        Koi payment record nahi mila.
                      </TableCell>
                    </TableRow>
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="expenses">
          <div className="mb-3 flex justify-end">
            <ExpenseFormDialog />
          </div>
          <Card>
            <CardContent className="p-0">
              {expensesError && (
                <p className="p-4 text-sm text-red-600">{expensesError.message}</p>
              )}
              <Table>
                <TableHeader>
                  <TableRow>
                    <TableHead>Category</TableHead>
                    <TableHead>Description</TableHead>
                    <TableHead>Amount</TableHead>
                    <TableHead>Date</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {(expenses || []).map((e) => (
                    <TableRow key={e.id}>
                      <TableCell className="font-medium">{e.category}</TableCell>
                      <TableCell>{e.description || "—"}</TableCell>
                      <TableCell>{formatINR(e.amount)}</TableCell>
                      <TableCell>{formatDateDMY(e.expense_date)}</TableCell>
                    </TableRow>
                  ))}
                  {(!expenses || expenses.length === 0) && !expensesError && (
                    <TableRow>
                      <TableCell colSpan={4} className="py-8 text-center text-sm text-gray-500">
                        Koi expense record nahi mila.
                      </TableCell>
                    </TableRow>
                  )}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>
      </Tabs>
    </div>
  );
}
