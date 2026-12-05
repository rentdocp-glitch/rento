-- Private storage bucket for KYC / agreement documents, with RLS scoped to
-- active rent_crm staff (see rent_crm.is_active_staff()).

insert into storage.buckets (id, name, public)
values ('documents', 'documents', false)
on conflict (id) do nothing;

create policy "rent_crm staff can manage documents bucket"
on storage.objects for all
to authenticated
using (bucket_id = 'documents' and rent_crm.is_active_staff())
with check (bucket_id = 'documents' and rent_crm.is_active_staff());
