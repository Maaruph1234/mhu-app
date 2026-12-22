-- Fixes "function gen_salt(unknown) does not exist" (Postgres error 42883)
-- on public.set_transaction_pin / verify_transaction_pin.
--
-- Root cause: pin_schema.sql ran `create extension if not exists pgcrypto;`
-- and Supabase installs new extensions into the `extensions` schema (not
-- `public`) by default. The two functions were defined with
-- `set search_path = public`, so Postgres couldn't find gen_salt()/crypt()
-- at all -- they simply aren't in that search path.
--
-- Fix: widen each function's search_path to include `extensions` too, so
-- Postgres finds gen_salt/crypt wherever pgcrypto actually landed. This
-- doesn't touch the function bodies -- just where they look for the
-- extension's functions.
--
-- Run this once in the Supabase SQL Editor (after pin_schema.sql).

alter function public.set_transaction_pin(text) set search_path = public, extensions;
alter function public.verify_transaction_pin(text) set search_path = public, extensions;
