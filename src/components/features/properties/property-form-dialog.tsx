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
import { createPropertyAction } from "@/app/(app)/properties/actions";
import { Plus } from "lucide-react";

export function PropertyFormDialog() {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSubmit(formData: FormData) {
    setPending(true);
    setError(null);
    const result = await createPropertyAction(formData);
    setPending(false);

    if (result.error) {
      setError(result.error);
      return;
    }
    toast.success("Property save ho gayi");
    setOpen(false);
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
          <Plus className="h-4 w-4" /> Add Property
        </Button>
      </DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Add Property</DialogTitle>
        </DialogHeader>
        <form action={handleSubmit} className="flex flex-col gap-4">
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="owner_mobile">Owner Mobile</Label>
              <Input id="owner_mobile" name="owner_mobile" maxLength={10} />
              <p className="text-xs text-gray-500">
                Existing owner mila toh link hoga, nahi toh naya basic owner record ban jayega.
              </p>
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="property_type">Property Type</Label>
              <Input id="property_type" name="property_type" placeholder="1BHK / 2BHK" />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="flat_number">Flat Number</Label>
              <Input id="flat_number" name="flat_number" />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="society_name">Society / Building *</Label>
              <Input id="society_name" name="society_name" required />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="locality">Locality *</Label>
              <Input id="locality" name="locality" required />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="city">City</Label>
              <Input id="city" name="city" defaultValue="Pune" />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="full_address">Full Address</Label>
              <Input id="full_address" name="full_address" />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="monthly_rent">Monthly Rent</Label>
              <Input id="monthly_rent" name="monthly_rent" type="number" />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="deposit">Deposit</Label>
              <Input id="deposit" name="deposit" type="number" />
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
