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
import { createLeadAction } from "@/app/(app)/leads/actions";
import { Plus } from "lucide-react";

export function LeadFormDialog() {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [leadType, setLeadType] = useState("tenant");

  async function handleSubmit(formData: FormData) {
    setPending(true);
    setError(null);
    formData.set("lead_type", leadType);

    const result = await createLeadAction(formData);
    setPending(false);

    if (result.error) {
      setError(result.error);
      return;
    }
    toast.success("Lead save ho gaya");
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
          <Plus className="h-4 w-4" /> Add Lead
        </Button>
      </DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Add Lead</DialogTitle>
        </DialogHeader>
        <form action={handleSubmit} className="flex flex-col gap-4">
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="customer_name">Name *</Label>
              <Input id="customer_name" name="customer_name" required />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="customer_mobile">Mobile *</Label>
              <Input id="customer_mobile" name="customer_mobile" required maxLength={10} />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label>Lead Type *</Label>
              <Select value={leadType} onValueChange={setLeadType}>
                <SelectTrigger>
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  <SelectItem value="owner">Owner</SelectItem>
                  <SelectItem value="tenant">Tenant</SelectItem>
                </SelectContent>
              </Select>
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="source">Source</Label>
              <Input id="source" name="source" placeholder="Facebook / Referral / etc" />
            </div>
            <div className="flex flex-col gap-1.5">
              <Label htmlFor="followup_date">Follow-up Date</Label>
              <Input id="followup_date" name="followup_date" type="date" />
            </div>
            <div className="col-span-2 flex flex-col gap-1.5">
              <Label htmlFor="remarks">Remarks</Label>
              <Input id="remarks" name="remarks" />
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
