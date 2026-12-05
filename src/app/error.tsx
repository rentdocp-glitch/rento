"use client";

import { useEffect } from "react";

export default function RootError({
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
    <div className="flex min-h-screen w-full flex-col items-center justify-center gap-3 p-6 text-center">
      <p className="font-medium text-gray-800">Kuch galat ho gaya</p>
      <p className="max-w-sm text-sm text-gray-500">
        Internet connection check karein aur dobara try karein.
      </p>
      <button
        onClick={() => reset()}
        className="rounded-md bg-blue-600 px-4 py-2 text-sm font-medium text-white hover:bg-blue-700"
      >
        Dobara try karein
      </button>
    </div>
  );
}
