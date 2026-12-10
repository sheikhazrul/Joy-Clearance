-- A tiny "something changed" row. Phones listen to this instead of receiving the whole
-- shared record on every save, then download the record once for several changes.
create table if not exists public.clearance_signal(
  id text primary key,
  version int not null,
  updated_at timestamptz not null default now()
);
alter table public.clearance_signal enable row level security;
revoke all on public.clearance_signal from anon, authenticated;
grant select on public.clearance_signal to authenticated;
drop policy if exists "signed-in read signal" on public.clearance_signal;
create policy "signed-in read signal" on public.clearance_signal for select to authenticated using (true);

create or replace function public.clearance_signal_bump() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.clearance_signal(id,version,updated_at) values(new.id,new.version,now())
  on conflict (id) do update set version=excluded.version, updated_at=excluded.updated_at;
  return new;
end $$;
revoke all on function public.clearance_signal_bump() from public, anon, authenticated;

drop trigger if exists clearance_state_signal on public.clearance_state;
create trigger clearance_state_signal after insert or update on public.clearance_state
  for each row execute function public.clearance_signal_bump();

insert into public.clearance_signal(id,version) select id,version from public.clearance_state
  on conflict (id) do nothing;

do $$ begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime')
     and not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='clearance_signal')
  then alter publication supabase_realtime add table public.clearance_signal; end if;
end $$;
