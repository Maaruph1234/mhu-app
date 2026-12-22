-- Profile picture upload. Adds a column to hold the photo's public URL and
-- a Storage bucket for the actual image files, with RLS so a user can only
-- write their own avatar but anyone can view any avatar (needed since
-- avatars show up in other people's Receive Money / transfer screens too).
--
-- Run this once in the Supabase SQL Editor.

alter table public.users add column if not exists avatar_url text;

-- Public bucket -- avatars are meant to be visible to other users (e.g. in
-- Receive Money, transaction lists), so there's no reason to gate reads.
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;

-- Anyone can view avatars (the bucket itself is public, but an explicit
-- policy is still required for the storage.objects table's own RLS).
drop policy if exists "Avatar images are publicly viewable" on storage.objects;
create policy "Avatar images are publicly viewable"
  on storage.objects for select
  using (bucket_id = 'avatars');

-- A user may only upload/replace/delete a file under their own user id
-- folder (path convention: '<user_id>/avatar.jpg') -- storage.foldername
-- splits the object path on '/' and (storage.foldername(name))[1] is the
-- first path segment.
drop policy if exists "Users can upload their own avatar" on storage.objects;
create policy "Users can upload their own avatar"
  on storage.objects for insert
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users can update their own avatar" on storage.objects;
create policy "Users can update their own avatar"
  on storage.objects for update
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users can delete their own avatar" on storage.objects;
create policy "Users can delete their own avatar"
  on storage.objects for delete
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
