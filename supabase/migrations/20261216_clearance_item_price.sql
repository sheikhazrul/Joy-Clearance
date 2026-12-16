-- Website prices for warehouse articles in the showroom quotation (16 Dec 2026), loaded from Joy_Clearance_Price_Check_16_Dec_v6.xlsx columns N (retail), O (discount), P (set price).
-- Applied to the Joy Clearance Workboard project with the data for the approved brands. Re-load when a new workbook version is uploaded.
create table if not exists public.clearance_item_price(stock_id text primary key, retail numeric, discount numeric, set_price numeric, source text, updated_at timestamptz not null default now());
alter table public.clearance_item_price enable row level security;
create policy "staff read item price" on public.clearance_item_price for select to authenticated using ((auth.jwt()->>'email') ilike '%@joyd.my');
create policy "managers change item price" on public.clearance_item_price for all to authenticated using (public.clearance_is_manager()) with check (public.clearance_is_manager());
