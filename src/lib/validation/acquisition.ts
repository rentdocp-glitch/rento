import { z } from "zod";

// One row of a bulk-uploaded acquisition contact (owner/property lead).
// Mirrors the Flutter app's _acqImportFields exactly, so a sheet made for
// one works unchanged in the other:
// owner_name, phone, property_type, society_name, flat_no, floor, road,
// property_description, locality, pincode, bhk, sqft, price_text, remarks
export const acquisitionContactSchema = z.object({
  owner_name: z.string().optional().or(z.literal("")),
  phone: z
    .string()
    .transform((v) => v.replace(/\D/g, "").slice(-10))
    .refine((v) => /^[6-9]\d{9}$/.test(v), "Valid 10-digit phone chahiye"),
  property_type: z.string().optional().or(z.literal("")),
  society_name: z.string().optional().or(z.literal("")),
  flat_no: z.string().optional().or(z.literal("")),
  floor: z.string().optional().or(z.literal("")),
  road: z.string().optional().or(z.literal("")),
  property_description: z.string().optional().or(z.literal("")),
  locality: z.string().optional().or(z.literal("")),
  pincode: z.string().optional().or(z.literal("")),
  bhk: z.string().optional().or(z.literal("")),
  sqft: z.string().optional().or(z.literal("")),
  price_text: z.string().optional().or(z.literal("")),
  remarks: z.string().optional().or(z.literal("")),
});

export type AcquisitionContactRowValues = z.infer<typeof acquisitionContactSchema>;
