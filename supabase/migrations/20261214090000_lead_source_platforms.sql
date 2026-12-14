-- Lead-source platform outreach tracker (MyGate, JustDial, IndiaMART, Sulekha,
-- co-living operators etc.) — see claude/ project doc for research notes.
create type rent_crm.lead_source_category as enum (
  'housing_society_app',
  'real_estate_portal',
  'local_directory',
  'coliving_operator',
  'classifieds',
  'other'
);

create type rent_crm.lead_source_status as enum (
  'not_viable',
  'not_contacted',
  'needs_owner_action',
  'form_submitted',
  'email_sent',
  'active',
  'ongoing'
);

create table rent_crm.lead_source_platforms (
  id uuid primary key default gen_random_uuid(),
  platform_name text not null,
  category rent_crm.lead_source_category not null default 'other',
  website text,
  contact_info text,
  partnership_model text,
  viability_notes text,
  status rent_crm.lead_source_status not null default 'not_contacted',
  next_action text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table rent_crm.lead_source_platforms enable row level security;

create policy lead_source_platforms_all on rent_crm.lead_source_platforms for all
  to authenticated using (rent_crm.is_active_staff()) with check (rent_crm.is_active_staff());

grant select, insert, update, delete on rent_crm.lead_source_platforms to authenticated;
