-- MHU transaction PIN — additive schema on top of the REAL, already-live
-- production database shared by both apps. Run this in the Supabase SQL
-- editor (same manual process used for dispatch_schema.sql and pin_schema.sql's
-- siblings in this folder).
--
-- Adds ONE new column (users.transaction_pin_hash) and three
-- SECURITY DEFINER RPCs to set/verify/check it. Nothing here touches an
-- existing column or table, and no RLS changes are required -- the RPCs
-- run as the definer and only ever read/write auth.uid()'s own row.
--
-- This is deliberately separate from the "login PIN" the Flutter app also
-- has -- the login PIN is a LOCAL, device-only quick-login convenience
-- (stored hashed in SharedPreferences, same trust level as the existing
-- biometric-login toggle) and never touches the backend. The transaction
-- PIN below is the one that actually gates money movement (send to MHU
-- user, send to bank), so it's stored server-side -- surviving reinstalls
-- and unaffected by clearing local app storage.

create extension if not exists pgcrypto;

alter table public.users add column if not exists transaction_pin_hash text;

-- Sets (or changes) the caller's own transaction PIN. Only ever called with
-- a PIN the caller already re-typed to confirm client-side -- this function
-- just validates the format and stores a bcrypt hash, never the raw PIN.
create or replace function public.set_transaction_pin(p_pin text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;
  if p_pin is null or p_pin !~ '^[0-9]{4,6}$' then
    raise exception 'PIN must be 4-6 digits';
  end if;

  update public.users
  set transaction_pin_hash = crypt(p_pin, gen_salt('bf'))
  where id = auth.uid();
end;
$$;

grant execute on function public.set_transaction_pin(text) to authenticated;

-- Verifies a PIN against the caller's own stored hash. Returns false (not
-- an error) both when the PIN is wrong AND when no PIN has been set yet --
-- callers should check has_transaction_pin() first to tell those apart and
-- prompt PIN setup instead of a "wrong PIN" message.
create or replace function public.verify_transaction_pin(p_pin text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_hash text;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  select transaction_pin_hash into v_hash from public.users where id = auth.uid();
  if v_hash is null then
    return false;
  end if;

  return v_hash = crypt(p_pin, v_hash);
end;
$$;

grant execute on function public.verify_transaction_pin(text) to authenticated;

create or replace function public.has_transaction_pin()
returns boolean
language sql
security definer
set search_path = public
as $$
  select transaction_pin_hash is not null
  from public.users
  where id = auth.uid();
$$;

grant execute on function public.has_transaction_pin() to authenticated;
