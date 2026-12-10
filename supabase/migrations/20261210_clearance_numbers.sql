-- Receipt, quotation, ticket and queue numbers issued by the database (signed-in staff only)
create table if not exists public.clearance_counters(key text primary key, n integer not null);
alter table public.clearance_counters enable row level security;

create or replace function public.next_clearance_no(p_key text, p_floor integer)
returns integer language sql security definer set search_path to 'public' as $$
  insert into public.clearance_counters as c(key, n) values (p_key, greatest(coalesce(p_floor,0),0) + 1)
  on conflict (key) do update set n = greatest(c.n, coalesce(p_floor,0)) + 1
  returning n;
$$;
revoke all on function public.next_clearance_no(text, integer) from public, anon;
grant execute on function public.next_clearance_no(text, integer) to authenticated;
