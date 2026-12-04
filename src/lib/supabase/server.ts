import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
import type { Database } from "@/types/database";

// Server-side Supabase client (Server Components, Route Handlers, Server
// Actions). Reads the user's session from cookies so RLS applies as that
// user, not as an anonymous visitor.
export async function createClient() {
  const cookieStore = await cookies();

  return createServerClient<Database, "rent_crm">(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      db: { schema: "rent_crm" },
      cookies: {
        getAll() {
          return cookieStore.getAll();
        },
        setAll(cookiesToSet) {
          try {
            cookiesToSet.forEach(({ name, value, options }) =>
              cookieStore.set(name, value, options)
            );
          } catch {
            // called from a Server Component where cookies can't be set;
            // middleware.ts refreshes the session instead.
          }
        },
      },
    }
  );
}

// Admin client — SERVICE ROLE KEY, server-only. Never import this from a
// client component or expose the key via NEXT_PUBLIC_*. Used only for
// operations that must bypass RLS deliberately (e.g. issuing signed URLs for
// KYC documents, or super_admin staff creation).
export function createAdminClient() {
  return createServerClient<Database, "rent_crm">(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.SUPABASE_SERVICE_ROLE_KEY!,
    {
      db: { schema: "rent_crm" },
      cookies: { getAll: () => [], setAll: () => {} },
    }
  );
}
