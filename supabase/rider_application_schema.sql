-- MHU rider application flow — additive schema on top of the REAL,
-- already-live production database shared by both apps. Run this in the
-- Supabase SQL editor, same manual process as dispatch_schema.sql (which
-- this depends on already having been run -- it created public.riders and
-- the riders_user_id_key unique constraint this file's upsert relies on).
--
-- WHY: "Become a Rider" used to silently create a blank `riders` row and
-- drop the user straight onto the rider dashboard -- no application, no
-- review, no vehicle/ID details collected at all (set_rider_online's
-- upsert only ever wrote user_id + is_online). This adds a real
-- application_status so a new applicant lands in a "pending" state instead
-- of immediately being treated as an active rider, plus the
-- vehicle/ID columns the application form actually collects.
--
-- Existing rows (anyone who already has a riders row from the old
-- instant-onboard flow) are backfilled to 'approved' below so nobody
-- already using the rider dashboard gets locked out by this change.
--
-- There's no admin app in this project yet, so review is manual: an
-- operator flips a pending row to 'approved' (or 'rejected') directly in
-- Supabase Table Editor -- same manual-ops pattern already used for
-- Payvessel/VTpass configuration elsewhere in this project.

alter table public.riders add column if not exists application_status text not null default 'approved';
alter table public.riders add column if not exists vehicle_type text;
alter table public.riders add column if not exists id_type text;
alter table public.riders add column if not exists id_number text;
alter table public.riders add column if not exists applied_at timestamptz not null default now();

do $$
begin
  alter table public.riders add constraint riders_application_status_check
    check (application_status in ('pending', 'approved', 'rejected'));
exception
  when duplicate_object then null;
end $$;

-- Backfill: anyone who already had a riders row before this migration was
-- already effectively "approved" (they were using the rider dashboard) --
-- the column default above only applies to rows that don't set it
-- explicitly, so this is belt-and-braces for any row inserted between the
-- default being added and this backfill running.
update public.riders set application_status = 'approved' where application_status is null;

-- Submits a NEW rider application (or re-applies after a rejection) --
-- distinct from set_rider_online (dispatch_schema.sql), which is only for
-- toggling an ALREADY-approved rider's presence. Always resets to
-- 'pending' so re-applying after a rejection requires review again, and
-- always sets is_online = false (an applicant can't go online until
-- approved).
create or replace function public.apply_to_be_rider(
  p_vehicle_type text,
  p_plate_number text,
  p_id_type text,
  p_id_number text
)
returns public.riders
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.riders;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;
  if p_vehicle_type is null or trim(p_vehicle_type) = '' then
    raise exception 'Vehicle type is required';
  end if;
  if p_plate_number is null or trim(p_plate_number) = '' then
    raise exception 'Plate number is required';
  end if;
  if p_id_type is null or trim(p_id_type) = '' then
    raise exception 'ID type is required';
  end if;
  if p_id_number is null or trim(p_id_number) = '' then
    raise exception 'ID number is required';
  end if;

  insert into public.riders (user_id, is_online, application_status, vehicle_type, plate_number, id_type, id_number, applied_at)
  values (auth.uid(), false, 'pending', p_vehicle_type, p_plate_number, p_id_type, p_id_number, now())
  on conflict (user_id) do update set
    is_online = false,
    application_status = 'pending',
    vehicle_type = excluded.vehicle_type,
    plate_number = excluded.plate_number,
    id_type = excluded.id_type,
    id_number = excluded.id_number,
    applied_at = now()
  returning * into v_row;

  return v_row;
end;
$$;

grant execute on function public.apply_to_be_rider(text, text, text, text) to authenticated;
