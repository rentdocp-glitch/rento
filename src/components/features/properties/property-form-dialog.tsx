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
import { createPropertyAction, updatePropertyAction } from "@/app/(app)/properties/actions";
import { Plus, Pencil } from "lucide-react";

export interface ExistingProperty {
  id: string;
  society_name: string | null;
  flat_number: string | null;
  locality: string | null;
  property_type: string | null;
  monthly_rent: number | null;
  deposit?: number | null;
  full_address?: string | null;
  city?: string | null;
  pincode?: string | null;
  furnishing_status?: string | null;
  property_status: string | null;
  ownerMobile?: string | null;
}

export function PropertyFormDialog({ property }: { property?: ExistingProperty }) {
  const router = useRouter();
  const isEdit = Boolean(property);
  const [open, setOpen] = useState(false);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSubmit(formData: FormData) {
    setPending(true);
    setError(null);
    const result = isEdit
      ? await updatePropertyAction(property!.id, formData)
      : await createPropertyAction(formData);
    setPending(false);

    if (result.error) {
      setError(result.error);
      return;
    }
    toast.success(isEdit ? "Property update ho gayi" : "Property save ho gayi");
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
        {isEdit ? (
          <Button size="sm" variant="outline">
            <Pencil className="h-4 w-4" /> Edit
          </Button>
        ) : (
          <Button size="sm">
            <Plus className="h-4 w-4" /> Add Property
          </Button>
        )}
      </DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{isEdit ? "Edit Property" : "Add Property"}</DialogTitle>
        </DialogHeader>
        <form action={handleSubmit} className="flex flex-col gap-4">
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="owner_mobile">Owner Mobile</Label>
              <Input
                id="owner_mobile"
                name="owner_mobile"
                maxLength={10}
                defaultValue={property?.ownerMobile || ""}
              />
              <p className="text-xs text-gray-500">
                Existing owner mila toh link hoga, nahi toh naya basic owner record ban jayega.
              </p>
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="property_type">Property Type</Label>
              <Input
                id="property_type"
                name="property_type"
                placeholder="1BHK / 2BHK"
                defaultValue={property?.property_type || ""}
              />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="flat_number">Flat Number</Label>
              <Input id="flat_number" name="flat_number" defaultValue={property?.flat_number || ""} />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="society_name">Society / Building *</Label>
              <Input
                id="society_name"
                name="society_name"
                required
                defaultValue={property?.society_name || ""}
              />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="locality">Locality *</Label>
              <Input id="locality" name="locality" required defaultValue={property?.locality || ""} />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="city">City</Label>
              <Input id="city" name="city" defaultValue={property?.city || "Pune"} />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="full_address">Full Address</Label>
              <Input
                id="full_address"
                name="full_address"
                defaultValue={property?.full_address || ""}
              />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="monthly_rent">Monthly Rent</Label>
              <Input
                id="monthly_rent"
                name="monthly_rent"
                type="number"
                defaultValue={property?.monthly_rent ?? ""}
              />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="deposit">Deposit</Label>
              <Input
                id="deposit"
                name="deposit"
                type="number"
                defaultValue={property?.deposit ?? ""}
              />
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
