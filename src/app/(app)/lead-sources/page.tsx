import { createClient } from "@/lib/supabase/server";
import { Card, CardContent } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import {
  Table,
  TableHeader,
  TableBody,
  TableRow,
  TableHead,
  TableCell,
} from "@/components/ui/table";
import type { LeadSourceCategory, LeadSourceStatus } from "@/types/database";

export const dynamic = "force-dynamic";

function statusVariant(
  status: LeadSourceStatus
): "secondary" | "default" | "destructive" | "success" | "warning" {
  if (status === "active" || status === "form_submitted" || status === "email_sent") return "success";
  if (status === "not_viable") return "destructive";
  if (status === "needs_owner_action") return "warning";
  return "secondary";
}

function categoryLabel(category: LeadSourceCategory): string {
  return {
    housing_society_app: "Housing Society App",
    real_estate_portal: "Real Estate Portal",
    local_directory: "Local Directory",
    coliving_operator: "Co-living Operator",
    classifieds: "Classifieds",
    other: "Other",
  }[category];
}

export default async function LeadSourcesPage() {
  const supabase = await createClient();

  const { data: platforms, error } = await supabase
    .from("lead_source_platforms")
    .select(
      "id, platform_name, category, website, contact_info, partnership_model, viability_notes, status, next_action, created_at"
    )
    .order("status", { ascending: true })
    .order("platform_name", { ascending: true });

  return (
    <div className="flex flex-col gap-4">
      <div>
        <h1 className="text-xl font-semibold">Lead-Source Platforms</h1>
        <p className="text-sm text-gray-500">
          MyGate, JustDial, IndiaMART, Sulekha, co-living operators aur real-estate portals ke
          partnership/outreach research — kya viable hai, kya nahi, aur next action kya hai.
        </p>
      </div>

      <Card>
        <CardContent className="p-0">
          {error && <p className="p-4 text-sm text-red-600">{error.message}</p>}
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Platform</TableHead>
                <TableHead>Category</TableHead>
                <TableHead>Contact</TableHead>
                <TableHead>Partnership model</TableHead>
                <TableHead>Viability</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Next action</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {(platforms || []).map((p) => (
                <TableRow key={p.id}>
                  <TableCell className="font-medium">
                    {p.website ? (
                      <a
                        href={p.website.startsWith("http") ? p.website : `https://${p.website.split(",")[0].trim()}`}
                        target="_blank"
                        rel="noreferrer"
                        className="text-blue-700 hover:underline"
                      >
                        {p.platform_name}
                      </a>
                    ) : (
                      p.platform_name
                    )}
                  </TableCell>
                  <TableCell className="text-xs text-gray-500">{categoryLabel(p.category)}</TableCell>
                  <TableCell className="max-w-[180px] truncate text-xs">{p.contact_info || "—"}</TableCell>
                  <TableCell className="max-w-[260px] text-xs text-gray-600">
                    {p.partnership_model || "—"}
                  </TableCell>
                  <TableCell className="max-w-[220px] text-xs text-gray-600">
                    {p.viability_notes || "—"}
                  </TableCell>
                  <TableCell>
                    <Badge variant={statusVariant(p.status)}>{p.status.replace(/_/g, " ")}</Badge>
                  </TableCell>
                  <TableCell className="max-w-[260px] text-xs text-gray-600">{p.next_action || "—"}</TableCell>
                </TableRow>
              ))}
              {(!platforms || platforms.length === 0) && !error && (
                <TableRow>
                  <TableCell colSpan={7} className="py-8 text-center text-sm text-gray-500">
                    Koi lead-source platform record nahi mila.
                  </TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </CardContent>
      </Card>
    </div>
  );
}
