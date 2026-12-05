import { z } from "zod";

export const DOCUMENT_TYPES = [
  "owner_aadhaar",
  "owner_pan",
  "tenant_aadhaar",
  "tenant_pan",
  "property_document",
  "supporting_document",
  "agreement_draft",
  "registered_agreement",
] as const;

export const DOCUMENT_TYPE_LABELS: Record<(typeof DOCUMENT_TYPES)[number], string> = {
  owner_aadhaar: "Owner Aadhaar",
  owner_pan: "Owner PAN",
  tenant_aadhaar: "Tenant Aadhaar",
  tenant_pan: "Tenant PAN",
  property_document: "Property Document",
  supporting_document: "Supporting Document",
  agreement_draft: "Agreement Draft",
  registered_agreement: "Registered Agreement",
};

export const documentUploadSchema = z
  .object({
    document_type: z.enum(DOCUMENT_TYPES),
    customer_id: z.string().uuid().optional().or(z.literal("")),
    agreement_id: z.string().uuid().optional().or(z.literal("")),
  })
  .refine((v) => Boolean(v.customer_id) || Boolean(v.agreement_id), {
    message: "Customer ya Agreement me se kam se kam ek select karein.",
    path: ["customer_id"],
  });

export type DocumentUploadValues = z.infer<typeof documentUploadSchema>;

export const MAX_DOCUMENT_BYTES = 10 * 1024 * 1024; // 10 MB
export const ALLOWED_DOCUMENT_MIME_TYPES = [
  "image/jpeg",
  "image/png",
  "image/webp",
  "application/pdf",
] as const;
