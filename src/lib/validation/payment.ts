import { z } from "zod";

export const paymentSchema = z.object({
  agreement_id: z.string().uuid("Agreement select karein"),
  amount: z.coerce.number().positive("Valid amount daalein"),
  payment_method: z.enum(["cash", "upi", "bank_transfer", "other"]),
  transaction_reference: z.string().optional().or(z.literal("")),
  payment_status: z.enum(["pending", "partial", "paid", "refunded"]).default("paid"),
  payment_date: z.string().min(1, "Date daalein"),
});

export type PaymentFormValues = z.infer<typeof paymentSchema>;

export const expenseSchema = z.object({
  category: z.string().min(2, "Category daalein"),
  description: z.string().optional().or(z.literal("")),
  amount: z.coerce.number().positive("Valid amount daalein"),
  expense_date: z.string().min(1, "Date daalein"),
});

export type ExpenseFormValues = z.infer<typeof expenseSchema>;
