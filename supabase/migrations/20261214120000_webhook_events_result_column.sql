-- Adds a small jsonb column to record what a webhook event resulted in
-- (e.g. which acquisition_contacts row a WhatsApp button-click updated),
-- without having to re-parse the raw payload every time.
alter table rent_crm.webhook_events add column if not exists result jsonb;
