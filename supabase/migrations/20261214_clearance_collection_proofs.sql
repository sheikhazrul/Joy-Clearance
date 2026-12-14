-- Private bucket for "customer collected" proof photos. No update or delete from the app.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('proofs','proofs',false,5242880,array['image/jpeg']) on conflict (id) do nothing;
create policy "joy staff add proof" on storage.objects for insert to authenticated
  with check (bucket_id='proofs' and (auth.jwt()->>'email') ilike '%@joyd.my');
create policy "joy staff view proof" on storage.objects for select to authenticated
  using (bucket_id='proofs' and (auth.jwt()->>'email') ilike '%@joyd.my');
