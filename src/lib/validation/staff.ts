import { z } from "zod";

export const staffSchema = z.object({
  full_name: z.string().min(2, "Naam daalein"),
  email: z.string().email("Valid email daalein"),
  phone: z
    .string()
    .regex(/^[6-9]\d{9}$/, "Valid 10-digit mobile daalein")
    .optional()
    .or(z.literal("")),
  role: z.enum(["super_admin", "manager", "telecaller", "operations", "accounts"]),
});

export type StaffFormValues = z.infer<typeof staffSchema>;

export const STAFF_ROLES = [
  "super_admin",
  "manager",
  "telecaller",
  "operations",
  "accounts",
] as const;
