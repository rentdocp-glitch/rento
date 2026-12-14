// Hand-written types matching the `rent_crm` Postgres schema (see
// supabase/migrations). Kept in sync manually for now; once the Supabase
// management API is reliably reachable again, `generate_typescript_types`
// can regenerate this file automatically.

export type StaffRole = "super_admin" | "manager" | "telecaller" | "operations" | "accounts";
export type CustomerType = "owner" | "tenant" | "both";
export type LeadType = "owner" | "tenant";
export type LeadStatus =
  | "New"
  | "Contacted"
  | "Interested"
  | "Follow-up"
  | "Booking Confirmed"
  | "Not Interested"
  | "Not Reachable"
  | "Converted"
  | "Closed";
export type AgreementStatus =
  | "New Enquiry"
  | "Customer Contacted"
  | "Booking Confirmed"
  | "Documents Pending"
  | "Documents Verified"
  | "Draft Prepared"
  | "Appointment Scheduled"
  | "Registration In Process"
  | "Agreement Completed"
  | "Document Delivered"
  | "Cancelled";
export type PartyRole = "owner" | "tenant" | "witness";
export type DocumentType =
  | "owner_aadhaar"
  | "owner_pan"
  | "tenant_aadhaar"
  | "tenant_pan"
  | "property_document"
  | "supporting_document"
  | "agreement_draft"
  | "registered_agreement";
export type VerificationStatus = "pending" | "verified" | "rejected";
export type TaskPriority = "low" | "medium" | "high" | "urgent";
export type TaskStatusT = "open" | "in_progress" | "done" | "cancelled";
export type PaymentMethod = "cash" | "upi" | "bank_transfer" | "other";
export type PaymentStatus = "pending" | "partial" | "paid" | "refunded";
export type AcquisitionStatus =
  | "Daily Data"
  | "New Data"
  | "Consent Pending"
  | "Eligible for WhatsApp"
  | "Campaign Sent"
  | "Delivered"
  | "Replied"
  | "Interested"
  | "Property Available"
  | "Tenant Finalized"
  | "Agreement Required"
  | "Follow-up"
  | "Converted"
  | "Not Interested"
  | "Invalid Number"
  | "Do Not Contact";
export type ConsentStatus = "unknown" | "opted_in" | "opted_out";
export type LeadSourceCategory =
  | "housing_society_app"
  | "real_estate_portal"
  | "local_directory"
  | "coliving_operator"
  | "classifieds"
  | "other";
export type LeadSourceStatus =
  | "not_viable"
  | "not_contacted"
  | "needs_owner_action"
  | "form_submitted"
  | "email_sent"
  | "active"
  | "ongoing";

export type LeadSourcePlatform = {
  id: string;
  platform_name: string;
  category: LeadSourceCategory;
  website: string | null;
  contact_info: string | null;
  partnership_model: string | null;
  viability_notes: string | null;
  status: LeadSourceStatus;
  next_action: string | null;
  created_at: string;
  updated_at: string;
};

export type Profile = {
  id: string;
  full_name: string;
  email: string;
  phone: string | null;
  role: StaffRole;
  active: boolean;
  created_at: string;
}

export type Customer = {
  id: string;
  customer_type: CustomerType;
  full_name: string;
  mobile: string;
  alternate_mobile: string | null;
  email: string | null;
  address: string | null;
  locality: string | null;
  notes: string | null;
  created_at: string;
  updated_at: string;
  archived_at: string | null;
}

export type Property = {
  id: string;
  owner_id: string | null;
  property_type: string | null;
  flat_number: string | null;
  society_name: string | null;
  locality: string | null;
  full_address: string | null;
  city: string | null;
  pincode: string | null;
  monthly_rent: number | null;
  deposit: number | null;
  furnishing_status: string | null;
  property_status: string;
  created_at: string;
}

export type Lead = {
  id: string;
  customer_id: string | null;
  property_id: string | null;
  lead_type: LeadType;
  source: string | null;
  status: LeadStatus;
  assigned_to: string | null;
  followup_date: string | null;
  remarks: string | null;
  created_at: string;
  updated_at: string;
}

// Owner/property leads collected for the "has this flat been rented?"
// acquisition outreach (bulk-imported or added one at a time, then messaged
// over WhatsApp from the mobile app). Shared with the Flutter app — same
// rent_crm.acquisition_contacts table, same columns/CHECK constraint.
export type AcquisitionContact = {
  id: string;
  owner_name: string | null;
  phone: string;
  property_description: string | null;
  locality: string | null;
  bhk: string | null;
  sqft: string | null;
  price_text: string | null;
  remarks: string | null;
  import_batch: string;
  import_source: string | null;
  acquisition_status: AcquisitionStatus;
  consent_status: ConsentStatus;
  consent_source: string | null;
  consent_recorded_at: string | null;
  assigned_to: string | null;
  converted_customer_id: string | null;
  created_at: string;
  updated_at: string;
  contact_notes: string | null;
  last_contact_at: string | null;
  opted_out: boolean;
  opted_out_at: string | null;
  society_name: string | null;
  flat_no: string | null;
  floor: string | null;
  road: string | null;
  pincode: string | null;
  property_type: string | null;
  phone_digits: string | null;
}

export type Agreement = {
  id: string;
  agreement_number: string | null;
  property_id: string | null;
  owner_id: string | null;
  tenant_id: string | null;
  agreement_type: string | null;
  monthly_rent: number | null;
  security_deposit: number | null;
  duration_months: number | null;
  start_date: string | null;
  end_date: string | null;
  service_fee: number | null;
  status: AgreementStatus;
  assigned_to: string | null;
  appointment_date: string | null;
  registration_reference: string | null;
  notes: string | null;
  created_at: string;
  updated_at: string;
}

export type AgreementParty = {
  id: string;
  agreement_id: string;
  customer_id: string;
  party_role: PartyRole;
}

export type DocumentRow = {
  id: string;
  customer_id: string | null;
  agreement_id: string | null;
  document_type: DocumentType;
  storage_path: string;
  verification_status: VerificationStatus;
  uploaded_by: string | null;
  created_at: string;
}

export type TaskRow = {
  id: string;
  title: string;
  customer_id: string | null;
  lead_id: string | null;
  agreement_id: string | null;
  assigned_to: string | null;
  due_date: string | null;
  priority: TaskPriority;
  status: TaskStatusT;
  created_at: string;
}

export type Payment = {
  id: string;
  agreement_id: string | null;
  customer_id: string | null;
  amount: number;
  payment_method: PaymentMethod;
  transaction_reference: string | null;
  payment_status: PaymentStatus;
  payment_date: string;
  created_at: string;
}

export type Expense = {
  id: string;
  category: string;
  description: string | null;
  amount: number;
  expense_date: string;
  created_by: string | null;
}

export type ActivityLog = {
  id: string;
  user_id: string | null;
  entity_type: string;
  entity_id: string | null;
  action: string;
  description: string | null;
  created_at: string;
}

export type Setting = {
  id: string;
  setting_key: string;
  setting_value: unknown;
  updated_at: string;
}

// Explicit (non-generic) per-table Row/Insert/Update/Relationships shapes for
// the `rent_crm` schema, matching what Supabase's own `generate_typescript_types`
// would produce. A generic `TableDef<T>` helper looks tidier but breaks
// supabase-js's `Schema extends GenericSchema` conditional-type check —
// every `.from(...)` call silently resolves to `never` — so each table is
// spelled out in full here instead.
export type Database = {
  rent_crm: {
    Tables: {
      profiles: {
        Row: Profile;
        Insert: Partial<Profile> & Pick<Profile, "id" | "full_name" | "email">;
        Update: Partial<Profile>;
        Relationships: [];
      };
      customers: {
        Row: Customer;
        Insert: Partial<Customer> & Pick<Customer, "full_name" | "mobile">;
        Update: Partial<Customer>;
        Relationships: [];
      };
      properties: {
        Row: Property;
        Insert: Partial<Property>;
        Update: Partial<Property>;
        Relationships: [
          {
            foreignKeyName: "properties_owner_id_fkey";
            columns: ["owner_id"];
            isOneToOne: false;
            referencedRelation: "customers";
            referencedColumns: ["id"];
          },
        ];
      };
      leads: {
        Row: Lead;
        Insert: Partial<Lead> & Pick<Lead, "lead_type">;
        Update: Partial<Lead>;
        Relationships: [
          {
            foreignKeyName: "leads_customer_id_fkey";
            columns: ["customer_id"];
            isOneToOne: false;
            referencedRelation: "customers";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "leads_property_id_fkey";
            columns: ["property_id"];
            isOneToOne: false;
            referencedRelation: "properties";
            referencedColumns: ["id"];
          },
        ];
      };
      acquisition_contacts: {
        Row: AcquisitionContact;
        Insert: Partial<AcquisitionContact> & Pick<AcquisitionContact, "phone" | "import_batch">;
        Update: Partial<AcquisitionContact>;
        Relationships: [
          {
            foreignKeyName: "acquisition_contacts_assigned_to_fkey";
            columns: ["assigned_to"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "acquisition_contacts_converted_customer_id_fkey";
            columns: ["converted_customer_id"];
            isOneToOne: false;
            referencedRelation: "customers";
            referencedColumns: ["id"];
          },
        ];
      };
      lead_source_platforms: {
        Row: LeadSourcePlatform;
        Insert: Partial<LeadSourcePlatform> & Pick<LeadSourcePlatform, "platform_name">;
        Update: Partial<LeadSourcePlatform>;
        Relationships: [];
      };
      agreements: {
        Row: Agreement;
        Insert: Partial<Agreement>;
        Update: Partial<Agreement>;
        Relationships: [
          {
            foreignKeyName: "agreements_property_id_fkey";
            columns: ["property_id"];
            isOneToOne: false;
            referencedRelation: "properties";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "agreements_owner_id_fkey";
            columns: ["owner_id"];
            isOneToOne: false;
            referencedRelation: "customers";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "agreements_tenant_id_fkey";
            columns: ["tenant_id"];
            isOneToOne: false;
            referencedRelation: "customers";
            referencedColumns: ["id"];
          },
        ];
      };
      agreement_parties: {
        Row: AgreementParty;
        Insert: Partial<AgreementParty> &
          Pick<AgreementParty, "agreement_id" | "customer_id" | "party_role">;
        Update: Partial<AgreementParty>;
        Relationships: [
          {
            foreignKeyName: "agreement_parties_agreement_id_fkey";
            columns: ["agreement_id"];
            isOneToOne: false;
            referencedRelation: "agreements";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "agreement_parties_customer_id_fkey";
            columns: ["customer_id"];
            isOneToOne: false;
            referencedRelation: "customers";
            referencedColumns: ["id"];
          },
        ];
      };
      documents: {
        Row: DocumentRow;
        Insert: Partial<DocumentRow> & Pick<DocumentRow, "document_type" | "storage_path">;
        Update: Partial<DocumentRow>;
        Relationships: [
          {
            foreignKeyName: "documents_customer_id_fkey";
            columns: ["customer_id"];
            isOneToOne: false;
            referencedRelation: "customers";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "documents_agreement_id_fkey";
            columns: ["agreement_id"];
            isOneToOne: false;
            referencedRelation: "agreements";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "documents_uploaded_by_fkey";
            columns: ["uploaded_by"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      tasks: {
        Row: TaskRow;
        Insert: Partial<TaskRow> & Pick<TaskRow, "title">;
        Update: Partial<TaskRow>;
        Relationships: [
          {
            foreignKeyName: "tasks_assigned_to_fkey";
            columns: ["assigned_to"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      payments: {
        Row: Payment;
        Insert: Partial<Payment> & Pick<Payment, "amount">;
        Update: Partial<Payment>;
        Relationships: [
          {
            foreignKeyName: "payments_agreement_id_fkey";
            columns: ["agreement_id"];
            isOneToOne: false;
            referencedRelation: "agreements";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "payments_customer_id_fkey";
            columns: ["customer_id"];
            isOneToOne: false;
            referencedRelation: "customers";
            referencedColumns: ["id"];
          },
        ];
      };
      expenses: {
        Row: Expense;
        Insert: Partial<Expense> & Pick<Expense, "category" | "amount">;
        Update: Partial<Expense>;
        Relationships: [];
      };
      activity_logs: {
        Row: ActivityLog;
        Insert: Partial<ActivityLog> & Pick<ActivityLog, "entity_type" | "action">;
        Update: Partial<ActivityLog>;
        Relationships: [];
      };
      settings: {
        Row: Setting;
        Insert: Partial<Setting> & Pick<Setting, "setting_key">;
        Update: Partial<Setting>;
        Relationships: [];
      };
    };
    Views: Record<string, never>;
    Functions: Record<string, never>;
    Enums: {
      staff_role: StaffRole;
      customer_type: CustomerType;
      lead_type: LeadType;
      lead_status: LeadStatus;
      agreement_status: AgreementStatus;
      party_role: PartyRole;
      document_type: DocumentType;
      verification_status: VerificationStatus;
      task_priority: TaskPriority;
      task_status: TaskStatusT;
      payment_method: PaymentMethod;
      payment_status: PaymentStatus;
    };
  };
}
