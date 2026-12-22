-- MHU dispatch feature — additive schema on top of the REAL, already-live
-- production database shared by both apps. Run this in the Supabase SQL
-- editor. Do NOT confuse this with supabase/schema.sql in this same
-- folder, which is stale/aspirational (see the deprecation note at its
-- top) — this file is written against the real, confirmed-existing
-- tables instead.
--
-- Confirmed-existing columns, taken from working, already-deployed client
-- queries (lib/shared/services/supabase_service.dart,
-- price_calculator_screen.dart, live_tracking_screen.dart,
-- business_dashboard_screen.dart, invoices_screen.dart) — NOT guessed:
--   users          id, phone_number, display_name, email, wallet_balance,
--                  user_type, account_number, is_online, created_at, business_name
--   dispatches     id, user_id, pickup, dropoff, package_type, delivery_type,
--                  amount, status, rider_lat, rider_lng, rider_id, created_at
--   riders         id, user_id, is_online, current_lat, current_lng, rating,
--                  plate_number
--   invoices       id, business_id, invoice_number, client_name, amount,
--                  description, status, created_at
--   chat_messages  dispatch_id, sender_id, sender_type, message, created_at
--
-- ============================================================================
-- READ BEFORE RUNNING — the RLS section near the bottom is the one part of
-- this file that can change existing behavior, not just add to it.
-- ============================================================================
-- Sections 1-4 below (new columns, accept_dispatch, update_dispatch_status,
-- set_rider_online, update_rider_location, realtime publication) are purely
-- additive and safe to run regardless of current state.
--
-- Section 5 (Row Level Security) is written assuming `dispatches` and
-- `riders` either have RLS already enabled with policies at least as
-- permissive as the ones below, OR have RLS disabled entirely (fully open
-- to any authenticated client, which is what the existing direct-from-Flutter
-- queries in supabase_service.dart / price_calculator_screen.dart /
-- business_dashboard_screen.dart currently rely on). If RLS is CURRENTLY
-- DISABLED on either table, running `alter table ... enable row level
-- security` will start ENFORCING the policies below and could break any
-- other, not-yet-audited code path that reads/writes these tables outside
-- the patterns this file was designed against (e.g. an admin tool, a
-- screen not covered in this pass, or a future edge function). Check
-- Supabase Dashboard → Authentication → Policies (or the shield icon in
-- Table Editor) for `dispatches`/`riders` before running Section 5, and
-- test against a staging project first if you have one.

-- ---------------------------------------------------------------------
-- 1. New columns
-- ---------------------------------------------------------------------
-- The booking flow (book_dispatch_screen.dart) already geocodes both
-- addresses via Mapbox, but nothing persisted the coordinates -- the old
-- code wrote the PICKUP coordinates into `rider_lat`/`rider_lng` by
-- mistake (a confusing reuse of columns that read as "rider's current
-- position"). New code (dispatch_service.dart) writes real pickup/dropoff
-- coordinates into these new columns instead and leaves rider_lat/rider_lng
-- untouched, in case anything else still reads them.
alter table public.dispatches add column if not exists pickup_lat double precision;
alter table public.dispatches add column if not exists pickup_lng double precision;
alter table public.dispatches add column if not exists dropoff_lat double precision;
alter table public.dispatches add column if not exists dropoff_lng double precision;
alter table public.dispatches add column if not exists accepted_at timestamptz;
alter table public.dispatches add column if not exists cancelled_at timestamptz;
alter table public.dispatches add column if not exists cancel_reason text;

-- `riders.user_id` needs to be unique for the upsert in set_rider_online()
-- below (`on conflict (user_id)`). Add it defensively -- skip if it
-- already exists (1:1 rider-to-user is the assumption everywhere else in
-- the app already, via `riders(*, users!inner(...))` joins).
do $$
begin
  alter table public.riders add constraint riders_user_id_key unique (user_id);
exception
  when duplicate_object then null;
  when duplicate_table then null;
end $$;

-- ---------------------------------------------------------------------
-- 2. Realtime -- dispatches is already streamed live by
-- business_dashboard_screen.dart in production, so it must already be in
-- the publication; added here defensively anyway. riders is new to
-- realtime (needed so live_tracking_screen.dart can subscribe to the
-- assigned rider's live position instead of faking movement with a timer).
-- ---------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'dispatches'
  ) then
    alter publication supabase_realtime add table public.dispatches;
  end if;
end $$;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'riders'
  ) then
    alter publication supabase_realtime add table public.riders;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 3. Rider presence + location
-- ---------------------------------------------------------------------
-- Upserts the caller's own riders row so toggling "online" for the very
-- first time doesn't require a pre-existing row (rider_dashboard_screen.dart
-- currently never writes anything -- this is the fix for that).
create or replace function public.set_rider_online(p_is_online boolean)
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

  insert into public.riders (user_id, is_online)
  values (auth.uid(), p_is_online)
  on conflict (user_id) do update set is_online = excluded.is_online
  returning * into v_row;

  return v_row;
end;
$$;

grant execute on function public.set_rider_online(boolean) to authenticated;

-- Called periodically (e.g. every 10-15s) by the rider app while they have
-- an active (assigned/in_transit) delivery.
create or replace function public.update_rider_location(p_lat double precision, p_lng double precision)
returns void
language sql
security definer
set search_path = public
as $$
  update public.riders set current_lat = p_lat, current_lng = p_lng where user_id = auth.uid();
$$;

grant execute on function public.update_rider_location(double precision, double precision) to authenticated;

-- ---------------------------------------------------------------------
-- 4. Dispatch lifecycle -- replaces the old "grab the first online rider"
-- auto-assignment (price_calculator_screen.dart / supabase_service.dart's
-- assignRiderToDispatch) with a real pull model: any online rider can see
-- pending requests and race to accept; whoever's UPDATE lands first wins,
-- because the WHERE clause only matches while the row is still
-- unclaimed -- Postgres's row-level locking makes this atomic without any
-- extra locking code.
-- ---------------------------------------------------------------------
create or replace function public.accept_dispatch(p_dispatch_id uuid)
returns public.dispatches
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rider_id uuid;
  v_row public.dispatches;
begin
  select id into v_rider_id from public.riders where user_id = auth.uid() and is_online = true;
  if v_rider_id is null then
    raise exception 'You must be an online rider to accept deliveries';
  end if;

  update public.dispatches
    set rider_id = v_rider_id, status = 'assigned', accepted_at = now()
  where id = p_dispatch_id and status = 'pending' and rider_id is null
  returning * into v_row;

  if v_row.id is null then
    raise exception 'This delivery is no longer available';
  end if;

  return v_row;
end;
$$;

grant execute on function public.accept_dispatch(uuid) to authenticated;

-- Forward-only status transitions: assigned rider marks in_transit/delivered;
-- the customer OR the assigned rider can cancel while it's still
-- pending/assigned (not once it's in_transit or already finished).
create or replace function public.update_dispatch_status(p_dispatch_id uuid, p_status text)
returns public.dispatches
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.dispatches;
  v_caller uuid := auth.uid();
  v_current record;
begin
  if p_status not in ('in_transit', 'delivered', 'cancelled') then
    raise exception 'Invalid status: %', p_status;
  end if;

  select d.*, r.user_id as rider_user_id into v_current
  from public.dispatches d
  left join public.riders r on r.id = d.rider_id
  where d.id = p_dispatch_id;

  if v_current.id is null then
    raise exception 'Delivery not found';
  end if;

  if p_status = 'cancelled' then
    if v_current.user_id != v_caller and v_current.rider_user_id is distinct from v_caller then
      raise exception 'Not authorized to cancel this delivery';
    end if;
    if v_current.status in ('delivered', 'cancelled') then
      raise exception 'This delivery can no longer be cancelled';
    end if;
    update public.dispatches set status = 'cancelled', cancelled_at = now()
      where id = p_dispatch_id returning * into v_row;
  else
    if v_current.rider_user_id is distinct from v_caller then
      raise exception 'Only the assigned rider can update this delivery''s status';
    end if;
    if p_status = 'in_transit' and v_current.status != 'assigned' then
      raise exception 'Delivery must be assigned before pickup';
    end if;
    if p_status = 'delivered' and v_current.status != 'in_transit' then
      raise exception 'Delivery must be in transit before it can be marked delivered';
    end if;
    update public.dispatches set status = p_status where id = p_dispatch_id returning * into v_row;
  end if;

  return v_row;
end;
$$;

grant execute on function public.update_dispatch_status(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- 5. Row Level Security -- READ THE WARNING AT THE TOP OF THIS FILE FIRST.
-- ---------------------------------------------------------------------
--
-- The dispatches<->riders policies below check EACH OTHER's table (a
-- rider-browsing policy on dispatches checks riders; a
-- viewing-assigned-rider policy on riders checks dispatches). A plain
-- correlated subquery for that cross-check makes Postgres re-run the
-- other table's RLS while it's already mid-evaluation of this one, which
-- Postgres reports as "infinite recursion detected in policy" (42P17).
-- The fix: wrap each cross-table check in a SECURITY DEFINER function.
-- Functions created here are owned by whichever role runs this script
-- (postgres, via the Supabase SQL editor), which bypasses RLS by default,
-- so the check *inside* the function doesn't re-trigger the caller's
-- policy -- breaking the cycle.
alter table public.dispatches enable row level security;
alter table public.riders enable row level security;

create or replace function public.is_registered_rider()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (select 1 from public.riders r where r.user_id = auth.uid());
$$;

grant execute on function public.is_registered_rider() to authenticated;

create or replace function public.owns_rider_row(p_rider_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (select 1 from public.riders r where r.id = p_rider_id and r.user_id = auth.uid());
$$;

grant execute on function public.owns_rider_row(uuid) to authenticated;

create or replace function public.has_dispatch_with_rider(p_rider_row_id uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.dispatches d
    where d.rider_id = p_rider_row_id and d.user_id = auth.uid()
  );
$$;

grant execute on function public.has_dispatch_with_rider(uuid) to authenticated;

drop policy if exists "Customers can view own dispatches" on public.dispatches;
create policy "Customers can view own dispatches" on public.dispatches
  for select using (auth.uid() = user_id);

drop policy if exists "Customers can create own dispatches" on public.dispatches;
create policy "Customers can create own dispatches" on public.dispatches
  for insert with check (auth.uid() = user_id);

drop policy if exists "Online riders can view pending dispatches" on public.dispatches;
create policy "Online riders can view pending dispatches" on public.dispatches
  for select using (
    status = 'pending' and public.is_registered_rider()
  );

drop policy if exists "Assigned rider can view own dispatch" on public.dispatches;
create policy "Assigned rider can view own dispatch" on public.dispatches
  for select using (
    dispatches.rider_id is not null and public.owns_rider_row(dispatches.rider_id)
  );

-- No direct UPDATE policy on dispatches on purpose -- all status/rider_id
-- changes go through accept_dispatch()/update_dispatch_status() above
-- (both security definer, so they bypass RLS deliberately and enforce
-- their own authorization checks instead).

drop policy if exists "Riders can view own row" on public.riders;
create policy "Riders can view own row" on public.riders
  for select using (auth.uid() = user_id);

drop policy if exists "Dispatch participants can view assigned rider" on public.riders;
create policy "Dispatch participants can view assigned rider" on public.riders
  for select using (
    public.has_dispatch_with_rider(riders.id)
  );

-- No direct INSERT/UPDATE policy on riders on purpose -- presence/location
-- writes go through set_rider_online()/update_rider_location() above.



