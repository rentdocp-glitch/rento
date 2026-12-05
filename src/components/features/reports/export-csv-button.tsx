"use client";

import { useState } from "react";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { Download } from "lucide-react";

export function ExportCsvButton({
  label,
  filename,
  action,
}: {
  label: string;
  filename: string;
  action: () => Promise<{ csv?: string; error?: string }>;
}) {
  const [pending, setPending] = useState(false);

  async function handleClick() {
    setPending(true);
    const result = await action();
    setPending(false);

    if (result.error || !result.csv) {
      toast.error("Export fail hua: " + (result.error || "Data nahi mila"));
      return;
    }

    const blob = new Blob([result.csv], { type: "text/csv;charset=utf-8;" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = filename;
    document.body.appendChild(link);
    link.click();
    link.remove();
    URL.revokeObjectURL(url);
    toast.success("Export ho gaya");
  }

  return (
    <Button size="sm" variant="outline" onClick={handleClick} disabled={pending}>
      <Download className="h-4 w-4" /> {pending ? "Exporting..." : label}
    </Button>
  );
}
