-- Local Supplier Stock page (16 Dec 2026): estimate list from LOCAL_SUPPLIER_STOCK_LEVEL.pdf, 103 rows. Check only: never deducted by sales.
-- Applied to the Joy Clearance Workboard project. The rows are kept only in the database because this repository is public.
-- jy_code = code exactly as on the supplier list. quote_code = Dynamod code to quote when the list's code is different (blank = same). code_check = still to be confirmed.
create table if not exists public.clearance_supplier_stock(
  id bigint generated always as identity primary key,
  sort int not null, supplier text not null, brand text not null,
  jy_code text not null default '', quote_code text not null default '', code_check boolean not null default false,
  item text not null, sku text not null default '', color text not null default '',
  qty_text text not null default '', qty int not null default 0, remarks text not null default '',
  loaded_at timestamptz not null default now(), updated_by text);
alter table public.clearance_supplier_stock enable row level security;
create policy "staff read supplier stock" on public.clearance_supplier_stock for select to authenticated using ((auth.jwt()->>'email') ilike '%@joyd.my');
create policy "managers change supplier stock" on public.clearance_supplier_stock for all to authenticated using (public.clearance_is_manager()) with check (public.clearance_is_manager());
