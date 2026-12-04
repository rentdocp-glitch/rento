import { z } from "zod";

export const customerSchema = z.object({
  full_name: z.string().min(2, "Naam kam se kam 2 characters ka ho"),
  mobile: z
    .string()
    .regex(/^[6-9]\d{9}$/, "Valid 10-digit Indian mobile number daalein"),
  alternate_mobile: z
    .string()
    .regex(/^[6-9]\d{9}$/, "Valid 10-digit mobile number daalein")
    .optional()
    .or(z.literal("")),
  email: z.string().email("Valid email daalein").optional().or(z.literal("")),
  customer_type: z.enum(["owner", "tenant", "both"]),
  locality: z.string().optional().or(z.literal("")),
  address: z.string().optional().or(z.literal("")),
  notes: z.string().optional().or(z.literal("")),
});

export type CustomerFormValues = z.infer<typeof customerSchema>;
