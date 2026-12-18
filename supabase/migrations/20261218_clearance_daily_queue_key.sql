-- Daily tent QR (18 Dec 2026). Staff show today's QR from their phone; the link carries a key that only works today.
-- Part 1 (additive, safe while the old QR still works): key table, staff function, keyed registration.
create table if not exists public.clearance_queue_key (
  day integer primary key,
  key text not null,
  created_at timestamptz not null default now()
);
alter table public.clearance_queue_key enable row level security; -- no policies: only the functions below read it

-- Today's key for signed-in Clearance staff. Made on first use each day (17-20 Dec, any time of day).
create or replace function public.clearance_queue_key_today()
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare t date := (now() at time zone 'Asia/Kuala_Lumpur')::date; d integer; k text;
begin
  if not exists (select 1 from clearance_staff where lower(email) = lower(coalesce(auth.jwt()->>'email',''))) then
    return jsonb_build_object('error','Only Clearance staff can show the tent QR.');
  end if;
  if t not between date '2026-12-17' and date '2026-12-20' then
    return jsonb_build_object('error','The tent QR works 17-20 Dec only.');
  end if;
  d := t - date '2026-12-17';
  insert into clearance_queue_key(day, key) values (d, substr(md5(random()::text || clock_timestamp()::text), 1, 10))
    on conflict (day) do nothing;
  select key into k from clearance_queue_key where day = d;
  return jsonb_build_object('day', d, 'key', k);
end $$;
revoke all on function public.clearance_queue_key_today() from public, anon;
grant execute on function public.clearance_queue_key_today() to authenticated;

-- The public queue page calls this. Wrong or missing key: no number.
create or replace function public.register_clearance_queue_key(p_key text, p_name text, p_phone text, p_email text, p_address text, p_area text, p_consent boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare d integer := clearance_queue_day();
begin
  if d is null then return jsonb_build_object('error','Registration is open 17-20 Dec from 8:30 AM.'); end if;
  if coalesce(p_key,'') = '' or not exists (select 1 from clearance_queue_key where day = d and key = p_key) then
    return jsonb_build_object('error','This QR is not valid today. Please scan the QR shown by our staff at the clearance tent.', 'badKey', true);
  end if;
  return register_clearance_queue(p_name, p_phone, p_email, p_address, p_area, p_consent);
end $$;
grant execute on function public.register_clearance_queue_key(text, text, text, text, text, text, boolean) to anon, authenticated;
