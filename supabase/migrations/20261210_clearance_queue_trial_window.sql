-- Trial mode for /q ends by itself on 16 Dec 2026, 5:00 PM Malaysia time.
create or replace function public.clearance_queue_day()
returns integer language plpgsql stable security definer set search_path to 'public' as $$
declare t timestamp := now() at time zone 'Asia/Kuala_Lumpur';
begin
  if t::date between date '2026-12-17' and date '2026-12-20' then
    if t::time >= time '09:00' then return t::date - date '2026-12-17'; end if;
  end if;
  if t < timestamp '2026-12-16 17:00' and exists (select 1 from clearance_settings where key='queue_test' and value='on') then
    return 0;
  end if;
  return null;
end $$;
revoke all on function public.clearance_queue_day() from public, anon, authenticated;
insert into public.clearance_settings(key,value) values ('queue_test','on') on conflict (key) do update set value='on';
