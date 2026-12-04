import { z } from "zod";

export const agreementSchema = z.object({
  property_id: z.string().uuid("Property select karein"),
  tenant_name: z.string().min(2, "Tenant ka naam daalein"),
  tenant_mobile: z.string().regex(/^[6-9]\d{9}$/, "Valid 10-digit mobile daalein"),
  agreement_type: z.string().optional().or(z.literal("")),
  monthly_rent: z.coerce.number().positive("Valid rent daalein"),
  security_deposit: z.coerce.number().min(0).optional(),
  duration_months: z.coerce.number().int().positive().default(11),
  start_date: z.string().min(1, "Start date daalein"),
  service_fee: z.coerce.number().min(0).optional(),
  notes: z.string().optional().or(z.literal("")),
});

export type AgreementFormValues = z.infer<typeof agreementSchema>;

export const AGREEMENT_STATUSES = [
  "New Enquiry",
  "Customer Contacted",
  "Booking Confirmed",
  "Documents Pending",
  "Documents Verified",
  "Draft Prepared",
  "Appointment Scheduled",
  "Registration In Process",
  "Agreement Completed",
  "Document Delivered",
  "Cancelled",
] as const;
