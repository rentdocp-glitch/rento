import { z } from "zod";

export const propertySchema = z.object({
  owner_mobile: z
    .string()
    .regex(/^[6-9]\d{9}$/, "Valid 10-digit owner mobile daalein")
    .optional()
    .or(z.literal("")),
  property_type: z.string().optional().or(z.literal("")),
  flat_number: z.string().optional().or(z.literal("")),
  society_name: z.string().min(1, "Society/building naam daalein"),
  locality: z.string().min(1, "Locality daalein"),
  full_address: z.string().optional().or(z.literal("")),
  city: z.string().optional().or(z.literal("")),
  pincode: z.string().optional().or(z.literal("")),
  monthly_rent: z.coerce.number().min(0).optional(),
  deposit: z.coerce.number().min(0).optional(),
  furnishing_status: z.string().optional().or(z.literal("")),
  property_status: z.string().optional().or(z.literal("")),
});

export type PropertyFormValues = z.infer<typeof propertySchema>;
