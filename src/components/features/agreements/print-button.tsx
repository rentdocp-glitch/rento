"use client";

import { Button } from "@/components/ui/button";
import { Printer } from "lucide-react";

/**
 * Prints/shares the current agreement detail page. Uses the browser's own
 * print dialog (window.print) — on Android this opens Chrome's native
 * print sheet, which itself offers "Save as PDF" and the system Share
 * sheet, so this covers print, PDF export, and sharing without needing a
 * separate PDF-generation library.
 */
export function PrintButton() {
  return (
    <Button size="sm" variant="outline" onClick={() => window.print()}>
      <Printer className="h-4 w-4" /> Print / Share
    </Button>
  );
}
