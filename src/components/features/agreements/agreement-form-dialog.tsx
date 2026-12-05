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
import { createAgreementAction } from "@/app/(app)/agreements/actions";
import { Plus } from "lucide-react";

export interface PropertyOption {
  id: string;
  label: string;
}

export function AgreementFormDialog({ properties }: { properties: PropertyOption[] }) {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [propertyId, setPropertyId] = useState("");

  async function handleSubmit(formData: FormData) {
    if (!propertyId) {
      setError("Property select karein.");
      return;
    }
    setPending(true);
    setError(null);
    formData.set("property_id", propertyId);

    const result = await createAgreementAction(formData);
    setPending(false);

    if (result.error) {
      setError(result.error);
      return;
    }
    toast.success("Agreement save ho gaya");
    setOpen(false);
    setPropertyId("");
    router.refresh();
  }

  return (
    <Dialog
      open={open}
      onOpenChange={(v) => {
        setOpen(v);
        if (!v) setError(null);
      }}
    >
      <DialogTrigger asChild>
        <Button size="sm">
          <Plus className="h-4 w-4" /> Add Agreement
        </Button>
      </DialogTrigger>
      <DialogContent className="max-h-[90vh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>Add Agreement</DialogTitle>
        </DialogHeader>
        <form action={handleSubmit} className="flex flex-col gap-4">
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label>Property *</Label>
              <Select value={propertyId} onValueChange={setPropertyId}>
                <SelectTrigger>
                  <SelectValue placeholder="Property chunein" />
                </SelectTrigger>
                <SelectContent>
                  {properties.length === 0 && (
                    <div className="px-2 py-1.5 text-sm text-gray-500">
                      Pehle Properties mein koi property add karein (owner ke saath).
                    </div>
                  )}
                  {properties.map((p) => (
                    <SelectItem key={p.id} value={p.id}>
                      {p.label}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="tenant_name">Tenant Name *</Label>
              <Input id="tenant_name" name="tenant_name" required />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="tenant_mobile">Tenant Mobile *</Label>
              <Input id="tenant_mobile" name="tenant_mobile" required maxLength={10} />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="agreement_type">Agreement Type</Label>
              <Input id="agreement_type" name="agreement_type" placeholder="Residential / Commercial" />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="start_date">Start Date *</Label>
              <Input id="start_date" name="start_date" type="date" required />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="monthly_rent">Monthly Rent (₹) *</Label>
              <Input id="monthly_rent" name="monthly_rent" type="number" required />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="security_deposit">Security Deposit (₹)</Label>
              <Input id="security_deposit" name="security_deposit" type="number" />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="duration_months">Duration (months)</Label>
              <Input id="duration_months" name="duration_months" type="number" defaultValue={11} />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="service_fee">Service Fee (₹)</Label>
              <Input id="service_fee" name="service_fee" type="number" />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="notes">Notes</Label>
              <Input id="notes" name="notes" />
            </div>
          </div>

          {error && <p className="text-sm text-red-600">{error}</p>}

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
