-- =====================================================================
-- VRN SALES MASTERY — 0004 Private storage for assignment photos/audio and roleplay recordings.
-- Files are never public: the app requests short-lived signed URLs (5 minutes).
-- =====================================================================
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('submissions', 'submissions', false, 26214400,
        array['image/jpeg','image/png','image/webp','audio/mpeg','audio/mp4','audio/webm','audio/ogg','video/mp4','application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- Upload only into your own folder: submissions/{your user id}/...
create policy vrn_upload_own_folder on storage.objects for insert to authenticated
  with check (bucket_id = 'submissions' and (storage.foldername(name))[1] = auth.uid()::text and public.caller_active());
-- Read: the owner, or a reviewer who holds the permission AND may see that employee
create policy vrn_read_authorised on storage.objects for select to authenticated
  using (bucket_id = 'submissions' and (((storage.foldername(name))[1] = auth.uid()::text and public.caller_active()) or public.can_open_media(name)));
-- Delete: owner only (retention clean-up runs with the service role)
create policy vrn_remove_own on storage.objects for delete to authenticated
  using (bucket_id = 'submissions' and (storage.foldername(name))[1] = auth.uid()::text);
