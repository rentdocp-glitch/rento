-- Fix: RLS alone is not enough for PostgREST. Postgres also requires base
-- table-level GRANTs to the authenticated role before PostgREST can run any
-- query against rent_crm's tables — tables created via raw SQL migration do
-- not get these automatically (unlike public-schema tables managed through
-- the Supabase dashboard UI, which are auto-granted).

grant select, insert, update, delete on all tables in schema rent_crm to authenticated;
grant usage on all sequences in schema rent_crm to authenticated;

alter default privileges in schema rent_crm
  grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema rent_crm
  grant usage on sequences to authenticated;

NOTIFY pgrst, 'reload schema';
