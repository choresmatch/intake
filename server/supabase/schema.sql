-- Intake: run once in Supabase -> SQL Editor (new project). Safe to re-run.

-- 1. Each user's app data (profile, scans, plan, habits...) as one JSON document.
create table if not exists public.user_snapshots (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  data       jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.user_snapshots enable row level security;
drop policy if exists "own snapshot" on public.user_snapshots;
create policy "own snapshot" on public.user_snapshots
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- 2. Who has paid. The app can only READ its own row; only the Stripe webhook writes.
create table if not exists public.entitlements (
  user_id                uuid primary key references auth.users (id) on delete cascade,
  active                 boolean not null default false,
  stripe_customer_id     text,
  stripe_subscription_id text,
  updated_at             timestamptz not null default now()
);
alter table public.entitlements enable row level security;
drop policy if exists "read own entitlement" on public.entitlements;
create policy "read own entitlement" on public.entitlements
  for select using (auth.uid() = user_id);

-- 3. Private photo storage: scan-photos/<user id>/<file>.jpg, each user sees only their folder.
insert into storage.buckets (id, name, public)
values ('scan-photos', 'scan-photos', false)
on conflict (id) do nothing;

drop policy if exists "own photos read"   on storage.objects;
drop policy if exists "own photos write"  on storage.objects;
drop policy if exists "own photos update" on storage.objects;
drop policy if exists "own photos delete" on storage.objects;
create policy "own photos read" on storage.objects for select
  using (bucket_id = 'scan-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own photos write" on storage.objects for insert
  with check (bucket_id = 'scan-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own photos update" on storage.objects for update
  using (bucket_id = 'scan-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own photos delete" on storage.objects for delete
  using (bucket_id = 'scan-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- 4. Table access. Newer Supabase projects don't grant this automatically; RLS above still limits each user to their own rows.
grant select, insert, update, delete on public.user_snapshots to authenticated;
grant select on public.entitlements to authenticated;
grant all on public.user_snapshots, public.entitlements to service_role;
