"use client";

import { createBrowserClient } from "@supabase/ssr";
import type { Database } from "@/types/database";

// Browser-side Supabase client. Uses only the publishable (anon) key — safe to
// ship to the client because every table has RLS enabled (see
// supabase/migrations). All data access goes through the `rent_crm` schema,
// which is kept completely separate from the resale-property business's
// `public` schema in the same Supabase project.
export function createClient() {
  return createBrowserClient<Database, "rent_crm">(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    { db: { schema: "rent_crm" } }
  );
}
