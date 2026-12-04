import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // This is an internal CRM: almost every page reads live, per-request data
  // from Supabase (dashboard metrics, customer/lead/agreement lists), so the
  // experimental Cache Components model (which expects most routes to be
  // statically cacheable by default) fights against that. Opt out and rely on
  // ordinary per-request rendering (`force-dynamic`) instead.
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
