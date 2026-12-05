"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogFooter,
  DialogTrigger,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  Select,
  SelectTrigger,
  SelectValue,
  SelectContent,
  SelectItem,
} from "@/components/ui/select";
import { createCustomerAction, updateCustomerAction } from "@/app/(app)/customers/actions";
import { Plus, Pencil } from "lucide-react";

export interface ExistingCustomer {
  id: string;
  full_name: string;
  mobile: string;
  alternate_mobile: string | null;
  email: string | null;
  customer_type: string;
  locality: string | null;
  address: string | null;
  notes: string | null;
}

export function CustomerFormDialog({ customer }: { customer?: ExistingCustomer }) {
  const router = useRouter();
  const isEdit = Boolean(customer);
  const [open, setOpen] = useState(false);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [duplicate, setDuplicate] = useState<{ id: string; full_name: string } | null>(null);
  const [customerType, setCustomerType] = useState(customer?.customer_type || "tenant");

  async function handleSubmit(formData: FormData) {
    setPending(true);
    setError(null);
    formData.set("customer_type", customerType);

    const result = isEdit
      ? await updateCustomerAction(customer!.id, formData)
      : await createCustomerAction(formData);
    setPending(false);

    if (result.duplicate) {
      setDuplicate(result.duplicate);
      return;
    }
    if (result.error) {
      setError(result.error);
      return;
    }
    toast.success(isEdit ? "Customer update ho gaya" : "Customer save ho gaya");
    setOpen(false);
    setDuplicate(null);
    router.refresh();
  }

  async function forceCreate(formData: FormData) {
    formData.set("force_create", "true");
    await handleSubmit(formData);
  }

  return (
    <Dialog
      open={open}
      onOpenChange={(v) => {
        setOpen(v);
        if (!v) {
          setError(null);
          setDuplicate(null);
        }
      }}
    >
      <DialogTrigger asChild>
        {isEdit ? (
          <Button size="sm" variant="outline">
            <Pencil className="h-4 w-4" /> Edit
          </Button>
        ) : (
          <Button size="sm">
            <Plus className="h-4 w-4" /> Add Customer
          </Button>
        )}
      </DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{isEdit ? "Edit Customer" : "Add Customer"}</DialogTitle>
        </DialogHeader>
        <form action={handleSubmit} className="flex flex-col gap-4">
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="full_name">Full Name *</Label>
              <Input id="full_name" name="full_name" required defaultValue={customer?.full_name} />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="mobile">Mobile *</Label>
              <Input
                id="mobile"
                name="mobile"
                required
                maxLength={10}
                defaultValue={customer?.mobile}
              />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="alternate_mobile">Alternate Mobile</Label>
              <Input
                id="alternate_mobile"
                name="alternate_mobile"
                maxLength={10}
                defaultValue={customer?.alternate_mobile || ""}
              />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="email">Email</Label>
              <Input id="email" name="email" type="email" defaultValue={customer?.email || ""} />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label>Type *</Label>
              <Select value={customerType} onValueChange={setCustomerType}>
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="owner">Owner</SelectItem>
                  <SelectItem value="tenant">Tenant</SelectItem>
                  <SelectItem value="both">Both</SelectItem>
                </SelectContent>
              </Select>
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="locality">Locality</Label>
              <Input id="locality" name="locality" defaultValue={customer?.locality || ""} />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="address">Address</Label>
              <Input id="address" name="address" defaultValue={customer?.address || ""} />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="notes">Notes</Label>
              <Input id="notes" name="notes" defaultValue={customer?.notes || ""} />
            </div>
          </div>

          {error && <p className="text-sm text-red-600">{error}</p>}

          {duplicate && (
            <div className="rounded-md border border-amber-200 bg-amber-50 p-3 text-sm text-amber-900">
              Yeh mobile number pehle se <strong>{duplicate.full_name}</strong> ke naam par
              existing hai. Phir bhi {isEdit ? "yahi save karna hai" : "naya customer banana hai"}?
              <div className="mt-2">
                <Button type="submit" size="sm" variant="outline" formAction={forceCreate}>
                  Haan, {isEdit ? "save karein" : "naya banayein"}
                </Button>
              </div>
            </div>
          )}

          <DialogFooter>
            <Button type="submit" disabled={pending}>
              {pending ? "Saving..." : "Save"}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
