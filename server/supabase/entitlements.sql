-- Who has paid for the 7-day plan. The app can only READ its own row;
-- only the stripe-webhook function (service role) can write.
create table if not exists public.entitlements (
  user_id            text primary key,          -- same id the app uses in user_snapshots.user_id
  active             boolean not null default false,
  stripe_customer_id text,
  stripe_subscription_id text,
  updated_at         timestamptz not null default now()
);

alter table public.entitlements enable row level security;

-- IMPORTANT: use the SAME expression your user_snapshots policy uses to match the signed-in user.
-- If that policy says `user_id = auth.uid()::text`, change the line below to match.
create policy "read own entitlement" on public.entitlements
  for select using (user_id = (auth.jwt() ->> 'sub'));
-- No insert/update/delete policies on purpose: the app can never grant itself access.
