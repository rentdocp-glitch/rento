import { z } from "zod";

export const leadSchema = z.object({
  customer_name: z.string().min(2, "Naam daalein"),
  customer_mobile: z.string().regex(/^[6-9]\d{9}$/, "Valid 10-digit mobile daalein"),
  lead_type: z.enum(["owner", "tenant"]),
  source: z.string().optional().or(z.literal("")),
  status: z
    .enum([
      "New",
      "Contacted",
      "Interested",
      "Follow-up",
      "Booking Confirmed",
      "Not Interested",
      "Not Reachable",
      "Converted",
      "Closed",
    ])
    .default("New"),
  followup_date: z.string().optional().or(z.literal("")),
  remarks: z.string().optional().or(z.literal("")),
});

export type LeadFormValues = z.infer<typeof leadSchema>;
