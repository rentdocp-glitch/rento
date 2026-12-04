-- Rento (Online Rent Agreement Service) CRM — initial schema
-- Creates the `rent_crm` schema, all enums/tables/relationships matching
-- src/types/database.ts, enables RLS, and adds role-based policies.

create schema if not exists rent_crm;

grant usage on schema rent_crm to anon, authenticated, service_role;
alter default privileges in schema rent_crm grant all on tables to service_role;

-- ---------- Enums ----------
create type rent_crm.staff_role as enum ('super_admin','manager','telecaller','operations','accounts');
create type rent_crm.customer_type as enum ('owner','tenant','both');
create type rent_crm.lead_type as enum ('owner','tenant');
create type rent_crm.lead_status as enum (
  'New','Contacted','Interested','Follow-up','Booking Confirmed',
  'Not Interested','Not Reachable','Converted','Closed'
);
create type rent_crm.agreement_status as enum (
  'New Enquiry','Customer Contacted','Booking Confirmed','Documents Pending',
  'Documents Verified','Draft Prepared','Appointment Scheduled',
  'Registration In Process','Agreement Completed','Document Delivered','Cancelled'
);
create type rent_crm.party_role as enum ('owner','tenant','witness');
create type rent_crm.document_type as enum (
  'owner_aadhaar','owner_pan','tenant_aadhaar','tenant_pan',
  'property_document','supporting_document','agreement_draft','registered_agreement'
);
create type rent_crm.verification_status as enum ('pending','verified','rejected');
create type rent_crm.task_priority as enum ('low','medium','high','urgent');
create type rent_crm.task_status as enum ('open','in_progress','done','cancelled');
create type rent_crm.payment_method as enum ('cash','upi','bank_transfer','other');
create type rent_crm.payment_status as enum ('pending','partial','paid','refunded');

-- ---------- Tables ----------
create table rent_crm.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  email text not null,
  phone text,
  role rent_crm.staff_role not null default 'telecaller',
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table rent_crm.customers (
  id uuid primary key default gen_random_uuid(),
  customer_type rent_crm.customer_type not null default 'tenant',
  full_name text not null,
  mobile text not null,
  alternate_mobile text,
  email text,
  address text,
  locality text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz
);
create unique index customers_mobile_key on rent_crm.customers (mobile) where archived_at is null;

create table rent_crm.properties (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid references rent_crm.customers(id) on delete set null,
  property_type text,
  flat_number text,
  society_name text,
  locality text,
  full_address text,
  city text default 'Pune',
  pincode text,
  monthly_rent numeric,
  deposit numeric,
  furnishing_status text,
  property_status text not null default 'active',
  created_at timestamptz not null default now()
);

create table rent_crm.leads (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid references rent_crm.customers(id) on delete set null,
  property_id uuid references rent_crm.properties(id) on delete set null,
  lead_type rent_crm.lead_type not null,
  source text,
  status rent_crm.lead_status not null default 'New',
  assigned_to uuid references rent_crm.profiles(id) on delete set null,
  followup_date date,
  remarks text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table rent_crm.agreements (
  id uuid primary key default gen_random_uuid(),
  agreement_number text unique,
  property_id uuid references rent_crm.properties(id) on delete set null,
  owner_id uuid references rent_crm.customers(id) on delete set null,
  tenant_id uuid references rent_crm.customers(id) on delete set null,
  agreement_type text,
  monthly_rent numeric,
  security_deposit numeric,
  duration_months int default 11,
  start_date date,
  end_date date,
  service_fee numeric,
  status rent_crm.agreement_status not null default 'New Enquiry',
  assigned_to uuid references rent_crm.profiles(id) on delete set null,
  appointment_date date,
  registration_reference text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table rent_crm.agreement_parties (
  id uuid primary key default gen_random_uuid(),
  agreement_id uuid not null references rent_crm.agreements(id) on delete cascade,
  customer_id uuid not null references rent_crm.customers(id) on delete cascade,
  party_role rent_crm.party_role not null
);

create table rent_crm.documents (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid references rent_crm.customers(id) on delete set null,
  agreement_id uuid references rent_crm.agreements(id) on delete set null,
  document_type rent_crm.document_type not null,
  storage_path text not null,
  verification_status rent_crm.verification_status not null default 'pending',
  uploaded_by uuid references rent_crm.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table rent_crm.tasks (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  customer_id uuid references rent_crm.customers(id) on delete set null,
  lead_id uuid references rent_crm.leads(id) on delete set null,
  agreement_id uuid references rent_crm.agreements(id) on delete set null,
  assigned_to uuid references rent_crm.profiles(id) on delete set null,
  due_date date,
  priority rent_crm.task_priority not null default 'medium',
  status rent_crm.task_status not null default 'open',
  created_at timestamptz not null default now()
);

create table rent_crm.payments (
  id uuid primary key default gen_random_uuid(),
  agreement_id uuid references rent_crm.agreements(id) on delete set null,
  customer_id uuid references rent_crm.customers(id) on delete set null,
  amount numeric not null,
  payment_method rent_crm.payment_method not null default 'cash',
  transaction_reference text,
  payment_status rent_crm.payment_status not null default 'paid',
  payment_date date not null default current_date,
  created_at timestamptz not null default now()
);

create table rent_crm.expenses (
  id uuid primary key default gen_random_uuid(),
  category text not null,
  description text,
  amount numeric not null,
  expense_date date not null default current_date,
  created_by uuid references rent_crm.profiles(id) on delete set null
);

create table rent_crm.activity_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references rent_crm.profiles(id) on delete set null,
  entity_type text not null,
  entity_id uuid,
  action text not null,
  description text,
  created_at timestamptz not null default now()
);

create table rent_crm.settings (
  id uuid primary key default gen_random_uuid(),
  setting_key text unique not null,
  setting_value jsonb,
  updated_at timestamptz not null default now()
);

-- ---------- updated_at triggers ----------
create or replace function rent_crm.set_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger trg_customers_updated_at before update on rent_crm.customers
  for each row execute function rent_crm.set_updated_at();
create trigger trg_leads_updated_at before update on rent_crm.leads
  for each row execute function rent_crm.set_updated_at();
create trigger trg_agreements_updated_at before update on rent_crm.agreements
  for each row execute function rent_crm.set_updated_at();

-- ---------- RLS ----------
alter table rent_crm.profiles enable row level security;
alter table rent_crm.customers enable row level security;
alter table rent_crm.properties enable row level security;
alter table rent_crm.leads enable row level security;
alter table rent_crm.agreements enable row level security;
alter table rent_crm.agreement_parties enable row level security;
alter table rent_crm.documents enable row level security;
alter table rent_crm.tasks enable row level security;
alter table rent_crm.payments enable row level security;
alter table rent_crm.expenses enable row level security;
alter table rent_crm.activity_logs enable row level security;
alter table rent_crm.settings enable row level security;

-- Helper: current user's role + active flag (security definer to avoid
-- recursive RLS lookups on profiles itself)
create or replace function rent_crm.current_profile()
returns rent_crm.profiles
language sql security definer stable
set search_path = rent_crm, pg_temp
as $$
  select * from rent_crm.profiles where id = auth.uid();
$$;

create or replace function rent_crm.is_active_staff() returns boolean
language sql security definer stable
set search_path = rent_crm, pg_temp
as $$
  select exists (select 1 from rent_crm.profiles where id = auth.uid() and active = true);
$$;

create or replace function rent_crm.has_role(roles rent_crm.staff_role[]) returns boolean
language sql security definer stable
set search_path = rent_crm, pg_temp
as $$
  select exists (
    select 1 from rent_crm.profiles
    where id = auth.uid() and active = true and role = any(roles)
  );
$$;

-- profiles: any active staff can read; only super_admin/manager can write
create policy profiles_select on rent_crm.profiles for select
  to authenticated using (rent_crm.is_active_staff());
create policy profiles_update_self on rent_crm.profiles for update
  to authenticated using (id = auth.uid() or rent_crm.has_role(array['super_admin','manager']::rent_crm.staff_role[]));
create policy profiles_admin_write on rent_crm.profiles for insert
  to authenticated with check (rent_crm.has_role(array['super_admin','manager']::rent_crm.staff_role[]));

-- generic staff tables: any active staff can select/insert/update
create policy customers_all on rent_crm.customers for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());
create policy properties_all on rent_crm.properties for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());
create policy leads_all on rent_crm.leads for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());
create policy agreements_all on rent_crm.agreements for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());
create policy agreement_parties_all on rent_crm.agreement_parties for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());
create policy tasks_all on rent_crm.tasks for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());
create policy documents_all on rent_crm.documents for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());
create policy activity_logs_select on rent_crm.activity_logs for select
  to authenticated using (rent_crm.is_active_staff());
create policy activity_logs_insert on rent_crm.activity_logs for insert
  to authenticated with check (rent_crm.is_active_staff());
create policy settings_all on rent_crm.settings for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());

-- payments/expenses: readable by all active staff, writable only by
-- super_admin/manager/accounts
create policy payments_select on rent_crm.payments for select
  to authenticated using (rent_crm.is_active_staff());
create policy payments_write on rent_crm.payments for insert
  to authenticated with check (rent_crm.has_role(array['super_admin','manager','accounts']::rent_crm.staff_role[]));
create policy payments_update on rent_crm.payments for update
  to authenticated using (rent_crm.has_role(array['super_admin','manager','accounts']::rent_crm.staff_role[]));
create policy expenses_select on rent_crm.expenses for select
  to authenticated using (rent_crm.is_active_staff());
create policy expenses_write on rent_crm.expenses for insert
  to authenticated with check (rent_crm.has_role(array['super_admin','manager','accounts']::rent_crm.staff_role[]));
