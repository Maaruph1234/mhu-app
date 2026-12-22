-- STALE / DO NOT RUN AS-IS: this file describes an early, aspirational
-- schema (`profiles`, `wallets` as a separate table) that was superseded
-- once the app was reconciled against the REAL production database. The
-- real, live schema uses `public.users` (not `profiles`) with a plain
-- `wallet_balance` column (not a separate `wallets` table), and
-- `transactions` uses `title`/`subtitle` rather than `description`/`fee`.
-- See the sibling web app project's `supabase/schema.sql` header comment
-- for the authoritative real shape. Left in place for history only —
-- new additive schema work (e.g. dispatch_schema.sql alongside this file)
-- is written against the real `users`/`riders`/`dispatches`/`invoices`
-- tables, not this one.
--
-- MHU Global — core schema. Run this in the Supabase SQL editor (or via
-- `supabase db push`) on a fresh project before wiring up the frontend.

create extension if not exists "uuid-ossp";

-- Profiles (1:1 with auth.users)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  email text not null,
  phone text unique not null,
  avatar_url text,
  referral_code text unique not null default substr(replace(uuid_generate_v4()::text, '-', ''), 1, 8),
  referred_by text,
  created_at timestamptz not null default now()
);

-- Wallets (1:1 with profiles)
create table if not exists public.wallets (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid unique not null references public.profiles(id) on delete cascade,
  balance numeric(14,2) not null default 0,
  currency text not null default 'NGN',
  updated_at timestamptz not null default now()
);

-- Transactions (append-only ledger)
create table if not exists public.transactions (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null,
  amount numeric(14,2) not null,
  fee numeric(14,2) not null default 0,
  status text not null default 'pending',
  reference text unique not null,
  description text,
  meta jsonb,
  created_at timestamptz not null default now()
);

-- Short-lived OTP codes (service_role access only, via edge function)
create table if not exists public.otp_codes (
  phone text primary key,
  code text not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);

-- Auto-create profile + wallet on signup
create or replace function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, full_name, email, phone)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    new.email,
    coalesce(new.raw_user_meta_data->>'phone', '')
  );
  insert into public.wallets (user_id) values (new.id);
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Row Level Security
alter table public.profiles enable row level security;
alter table public.wallets enable row level security;
alter table public.transactions enable row level security;

create policy "Users can view own profile" on public.profiles
  for select using (auth.uid() = id);
create policy "Users can update own profile" on public.profiles
  for update using (auth.uid() = id);

create policy "Users can view own wallet" on public.wallets
  for select using (auth.uid() = user_id);

create policy "Users can view own transactions" on public.transactions
  for select using (auth.uid() = user_id);

-- otp_codes has NO policies on purpose — only the service_role key (used
-- inside the smsala-send-otp edge function) can read/write it.

-- Wallet-to-wallet transfer, atomic. Looks up the recipient by phone, email,
-- or referral code, and moves funds between wallets in a single transaction.
-- Call from the client with: supabase.rpc('transfer_funds', { p_identifier, p_amount, p_note })
create or replace function public.transfer_funds(p_identifier text, p_amount numeric, p_note text default null)
returns json as $$
declare
  sender_id uuid := auth.uid();
  recipient_id uuid;
  sender_wallet record;
  recipient_wallet record;
  ref text := 'TRF-' || extract(epoch from now())::bigint || '-' || floor(random() * 1000000)::text;
begin
  if sender_id is null then
    raise exception 'Not authenticated';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Invalid amount';
  end if;

  select id into recipient_id from public.profiles
    where phone = p_identifier or email = p_identifier or referral_code = p_identifier
    limit 1;

  if recipient_id is null then
    raise exception 'Recipient not found';
  end if;

  if recipient_id = sender_id then
    raise exception 'Cannot transfer to yourself';
  end if;

  select * into sender_wallet from public.wallets where user_id = sender_id for update;
  select * into recipient_wallet from public.wallets where user_id = recipient_id for update;

  if sender_wallet.balance < p_amount then
    raise exception 'Insufficient balance';
  end if;

  update public.wallets set balance = balance - p_amount, updated_at = now() where user_id = sender_id;
  update public.wallets set balance = balance + p_amount, updated_at = now() where user_id = recipient_id;

  insert into public.transactions (user_id, type, amount, fee, status, reference, description)
  values (sender_id, 'transfer_out', p_amount, 0, 'successful', ref, coalesce(p_note, 'Transfer to ' || p_identifier));

  insert into public.transactions (user_id, type, amount, fee, status, reference, description)
  values (recipient_id, 'transfer_in', p_amount, 0, 'successful', ref || '-IN', coalesce(p_note, 'Transfer received'));

  return json_build_object('success', true, 'reference', ref);
end;
$$ language plpgsql security definer;

-- ---------------------------------------------------------------------
-- Xpress Wallet (Providus Bank) integration — wallet funding rail.
-- Every user gets a dedicated virtual account (BVN-linked, issued at
-- Providus Bank via the Xpress Wallet API) that they transfer real money
-- into. The xpresswallet-webhook edge function credits `wallets.balance`
-- automatically when a transfer lands.
-- ---------------------------------------------------------------------

alter table public.profiles add column if not exists bvn text;
alter table public.profiles add column if not exists date_of_birth date;
alter table public.profiles add column if not exists address text;

create table if not exists public.xpresswallet_accounts (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid unique not null references public.profiles(id) on delete cascade,
  xw_customer_id text not null,
  xw_wallet_id text not null,
  account_number text not null,
  account_name text not null,
  bank_name text not null,
  bank_code text,
  status text not null default 'ACTIVE',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.xpresswallet_accounts enable row level security;

create policy "Users can view own xpresswallet account" on public.xpresswallet_accounts
  for select using (auth.uid() = user_id);

-- No insert/update/delete policies on purpose — only the service_role key
-- (used inside the xpresswallet-create-wallet and xpresswallet-webhook edge
-- functions) can write to this table.
