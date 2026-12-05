"use client";

import { useEffect } from "react";
import { Button } from "@/components/ui/button";
import { AlertTriangle, RotateCw } from "lucide-react";

/**
 * Catches any runtime error inside the authenticated app shell (a failed
 * Supabase query, a network drop on slow mobile internet, etc.) so staff
 * see a friendly retry screen instead of a blank page or Next.js's default
 * unstyled crash screen.
 */
export default function AppError({
  error,
  reset,
}: {
  error: Error & { digest?: string };
  reset: () => void;
}) {
  useEffect(() => {
    console.error(error);
  }, [error]);

  return (
    <div className="flex h-full min-h-[300px] w-full flex-col items-center justify-center gap-3 p-6 text-center">
      <AlertTriangle className="h-10 w-10 text-amber-500" />
      <p className="font-medium text-gray-800">Kuch galat ho gaya</p>
      <p className="max-w-sm text-sm text-gray-500">
        Shayad internet connection slow/unavailable hai, ya data load karne me dikkat aayi.
        Dobara try karein.
      </p>
      <Button size="sm" onClick={() => reset()}>
        <RotateCw className="h-4 w-4" /> Dobara try karein
      </Button>
    </div>
  );
}
