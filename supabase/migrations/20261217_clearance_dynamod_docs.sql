-- Dynamod invoice and receipt numbers for each quotation the workboard has sent (17 Dec 2026). Read-only copy, filled by the dynamod-docs function.
create table if not exists public.clearance_dynamod_docs(
  quotation_no text primary key,
  ref text,                       -- CLR-0029 or QT-0024
  invoices jsonb not null default '[]',   -- [{no,total,voided}]
  receipts jsonb not null default '[]',   -- [{no,amount,methods}]
  total numeric, paid numeric, status text,
  checked_at timestamptz not null default now());
alter table public.clearance_dynamod_docs enable row level security;
create policy "staff read dynamod docs" on public.clearance_dynamod_docs for select to authenticated
  using (exists(select 1 from public.clearance_staff s where lower(s.email)=lower(auth.jwt()->>'email')));
