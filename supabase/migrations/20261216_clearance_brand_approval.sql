-- Brand approval for the showroom quotation item list (16 Dec 2026). Applied to the Joy Clearance Workboard project.
create table if not exists public.clearance_brand_approval(brand text primary key, approved boolean not null default false, updated_by text, updated_at timestamptz not null default now());
create table if not exists public.clearance_sku_block(stock_id text primary key, brand text, blocked_by text, blocked_at timestamptz not null default now());
alter table public.clearance_brand_approval enable row level security;
alter table public.clearance_sku_block enable row level security;
create or replace function public.clearance_is_manager() returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.clearance_staff s where lower(s.email)=lower(auth.jwt()->>'email') and s.name in ('Sheikh Azrul','Shazwan')) $$;
create policy "staff read brand approval" on public.clearance_brand_approval for select to authenticated using ((auth.jwt()->>'email') ilike '%@joyd.my');
create policy "managers change brand approval" on public.clearance_brand_approval for all to authenticated using (public.clearance_is_manager()) with check (public.clearance_is_manager());
create policy "staff read sku block" on public.clearance_sku_block for select to authenticated using ((auth.jwt()->>'email') ilike '%@joyd.my');
create policy "managers change sku block" on public.clearance_sku_block for all to authenticated using (public.clearance_is_manager()) with check (public.clearance_is_manager());
-- Seed: 25 brands, first 11 approved on 16 Dec 2026 (see the live table for current state).
