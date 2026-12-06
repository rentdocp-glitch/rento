// create-staff — Supabase Edge Function
//
// Purpose: create a new staff login (Supabase Auth user + rent_crm.profiles
// row) WITHOUT ever putting the Supabase service-role key inside the
// Flutter app or any other client. The service-role key lives only here,
// server-side, injected automatically by Supabase as the SUPABASE_SERVICE_ROLE_KEY
// environment variable — it is never sent to, stored in, or reachable
// from the mobile app.
//
// Who can call this: any authenticated user, but the function itself
// checks (server-side, using the caller's own JWT) that the caller is an
// ACTIVE staff member with role super_admin or manager before doing
// anything — mirroring the same rule the web app's existing staff-add
// flow already enforces. A manager cannot create a super_admin (role
// escalation guard below); only an existing super_admin can.
//
// What it does NOT do: it never deletes, deactivates, or modifies any
// existing staff/profile row. It only inserts a new one. Existing data
// is untouched.
//
// Deploy with: supabase functions deploy create-staff (or via the
// Supabase MCP tool / dashboard). Requires verify_jwt = true (default).

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;

const ALLOWED_ROLES = ["super_admin", "manager", "telecaller", "operations", "accounts"];
const CREATOR_ROLES_THAT_MAY_CREATE_STAFF = ["super_admin", "manager"];

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

// Generates a random, readable-enough temporary password. The caller
// shows this once (e.g. to copy into a WhatsApp message) and it is
// never logged or stored anywhere beyond that one response.
function generateTempPassword(): string {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789";
  const bytes = new Uint8Array(12);
  crypto.getRandomValues(bytes);
  let out = "";
  for (const b of bytes) out += chars[b % chars.length];
  return out;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return jsonResponse({ error: "Use POST" }, 405);
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return jsonResponse({ error: "Missing Authorization header" }, 401);
  }

  let payload: { full_name?: string; email?: string; phone?: string; role?: string };
  try {
    payload = await req.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON body" }, 400);
  }

  const full_name = (payload.full_name ?? "").trim();
  const email = (payload.email ?? "").trim().toLowerCase();
  const phone = (payload.phone ?? "").trim();
  const role = (payload.role ?? "").trim();

  if (!full_name || !email || !role) {
    return jsonResponse({ error: "full_name, email and role are required" }, 400);
  }
  if (!ALLOWED_ROLES.includes(role)) {
    return jsonResponse({ error: `role must be one of: ${ALLOWED_ROLES.join(", ")}` }, 400);
  }

  // 1. Identify the caller and confirm they're an active super_admin/manager,
  //    using the caller's own JWT (anon key + their Authorization header),
  //    so this goes through the real rent_crm RLS rather than trusting any
  //    client-supplied claim about who they are.
  const callerClient = createClient(SUPABASE_URL, ANON_KEY, {
    global: { headers: { Authorization: authHeader } },
  });

  const { data: userData, error: userError } = await callerClient.auth.getUser();
  if (userError || !userData?.user) {
    return jsonResponse({ error: "Could not verify caller identity" }, 401);
  }

  const { data: callerProfile, error: profileError } = await callerClient
    .schema("rent_crm")
    .from("profiles")
    .select("role, active")
    .eq("id", userData.user.id)
    .maybeSingle();

  if (profileError || !callerProfile) {
    return jsonResponse({ error: "Could not verify caller's staff profile" }, 403);
  }
  if (!callerProfile.active || !CREATOR_ROLES_THAT_MAY_CREATE_STAFF.includes(callerProfile.role)) {
    return jsonResponse({ error: "Only an active super_admin or manager can create staff logins" }, 403);
  }
  if (role === "super_admin" && callerProfile.role !== "super_admin") {
    return jsonResponse({ error: "Only a super_admin can create another super_admin" }, 403);
  }

  // 2. Everything checks out — use the service-role client (server-side
  //    only, never exposed to any client) to create the Auth user and
  //    the matching profile row.
  const adminClient = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

  const tempPassword = generateTempPassword();
  const { data: createdUser, error: createError } = await adminClient.auth.admin.createUser({
    email,
    password: tempPassword,
    email_confirm: true,
  });

  if (createError || !createdUser?.user) {
    return jsonResponse({ error: createError?.message ?? "Could not create the Auth user" }, 400);
  }

  const { error: insertError } = await adminClient
    .schema("rent_crm")
    .from("profiles")
    .insert({
      id: createdUser.user.id,
      full_name,
      email,
      phone: phone || null,
      role,
      active: true,
    });

  if (insertError) {
    // Roll back the orphaned Auth user so a failed staff-add doesn't
    // leave a login with no matching profile row.
    await adminClient.auth.admin.deleteUser(createdUser.user.id);
    return jsonResponse({ error: insertError.message }, 400);
  }

  return jsonResponse({
    id: createdUser.user.id,
    email,
    full_name,
    role,
    temp_password: tempPassword,
  });
});
