-- Tent QR registration opens 8:30 AM (was 9:00 AM), 17-20 Dec 2026. Tent still opens 10:00 AM.
create or replace function public.clearance_queue_day()
returns integer language plpgsql stable security definer set search_path to 'public' as $$
declare t timestamp := now() at time zone 'Asia/Kuala_Lumpur';
begin
  if t::date between date '2026-12-17' and date '2026-12-20' then
    if t::time >= time '08:30' then return t::date - date '2026-12-17'; end if;
  end if;
  return null;
end $$;
revoke all on function public.clearance_queue_day() from public, anon, authenticated;
-- Same function, only the closed message changes.
do $$ begin
  execute replace(pg_get_functiondef('public.register_clearance_queue(text,text,text,text,text,boolean)'::regprocedure),
    'Registration is open 17-20 Dec from 9:00 AM.', 'Registration is open 17-20 Dec from 8:30 AM.');
end $$;
