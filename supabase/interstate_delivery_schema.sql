-- Interstate (Abuja <-> Kano) parcel delivery -- a request-form flow, NOT
-- the same auto-match-a-nearby-rider model book_dispatch_screen.dart uses
-- for local same-city trips. An interstate run is a genuinely different
-- operation (MHU picks up from the sender's home, arranges the actual
-- interstate transport, and delivers to the recipient's home on the other
-- end) that a live "nearest online rider" match doesn't fit. So this is a
-- separate table from `dispatches`: a customer submits a request here, and
-- MHU staff follow up manually (call to confirm pickup time/cost, arrange
-- the actual transport) via the Supabase Table Editor -- there's no rider-
-- facing app screen for this table, by design, until/unless this becomes
-- higher volume and warrants automating.
--
-- Run this in the Supabase SQL editor (same method as the other
-- *_schema.sql files in this folder).

create table if not exists public.interstate_delivery_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  from_city text not null check (from_city in ('Abuja', 'Kano')),
  to_city text not null check (to_city in ('Abuja', 'Kano') and to_city != from_city),
  pickup_address text not null,
  pickup_contact_name text not null,
  pickup_contact_phone text not null,
  dropoff_address text not null,
  dropoff_contact_name text not null,
  dropoff_contact_phone text not null,
  package_description text not null,
  package_size text not null check (package_size in ('Small', 'Medium', 'Large')),
  status text not null default 'pending' check (status in ('pending', 'contacted', 'completed', 'cancelled')),
  created_at timestamptz not null default now()
);

create index if not exists interstate_delivery_requests_user_id_idx
  on public.interstate_delivery_requests(user_id);

alter table public.interstate_delivery_requests enable row level security;

drop policy if exists "Customers can view own interstate requests" on public.interstate_delivery_requests;
create policy "Customers can view own interstate requests" on public.interstate_delivery_requests
  for select using (auth.uid() = user_id);

drop policy if exists "Customers can create own interstate requests" on public.interstate_delivery_requests;
create policy "Customers can create own interstate requests" on public.interstate_delivery_requests
  for insert with check (auth.uid() = user_id);

-- No UPDATE/DELETE policy for customers on purpose -- once submitted, only
-- staff (via the Supabase dashboard, using the service role which bypasses
-- RLS) should change status.
