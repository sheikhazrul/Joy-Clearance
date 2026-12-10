-- Public queue registration (page /q). Open 17-20 Dec 2026 from 9:00 AM Malaysia time,
-- or while clearance_settings has queue_test = on (for testing only).
create table if not exists public.clearance_settings(key text primary key, value text not null);
alter table public.clearance_settings enable row level security;

create or replace function public.clearance_queue_day()
returns integer language plpgsql stable security definer set search_path to 'public' as $$
declare t timestamp := now() at time zone 'Asia/Kuala_Lumpur';
begin
  if t::date between date '2026-12-17' and date '2026-12-20' then
    if t::time >= time '09:00' then return t::date - date '2026-12-17'; end if;
  end if;
  if exists (select 1 from clearance_settings where key='queue_test' and value='on') then
    return greatest(0, least(3, t::date - date '2026-12-17'));
  end if;
  return null;
end $$;

create or replace function public.register_clearance_queue(
  p_name text, p_phone text, p_email text, p_address text, p_area text, p_consent boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  d integer := clearance_queue_day();
  ph text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g');
  nm text := upper(btrim(coalesce(p_name,'')));
  em text := lower(btrim(coalesce(p_email,'')));
  ad text := btrim(coalesce(p_address,''));
  ar text := btrim(coalesce(p_area,''));
  st jsonb; no_ integer; floor_ integer; last_to integer; cur jsonb; reg jsonb; at_ text; late boolean;
begin
  if d is null then return jsonb_build_object('error','Registration is open 17-20 Dec from 9:00 AM.'); end if;
  if ph ~ '^60' then ph := '0' || substr(ph,3); end if;
  if ph !~ '^01(1[0-9]{8}|[02-9][0-9]{7})$' then return jsonb_build_object('error','Key in a valid Malaysian mobile number.'); end if;
  if length(nm) < 2 or length(nm) > 80 then return jsonb_build_object('error','Full name is required.'); end if;
  if em !~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' or length(em) > 120 then return jsonb_build_object('error','Key in a valid email.'); end if;
  if length(ad) < 8 or length(ad) > 300 then return jsonb_build_object('error','Delivery address is required.'); end if;
  if ar = '' or length(ar) > 80 then return jsonb_build_object('error','Pick your area / state.'); end if;
  if not coalesce(p_consent,false) then return jsonb_build_object('error','Please tick the consent box.'); end if;

  select data into st from clearance_state where id='trial' for update;
  if st is null or st = '{}'::jsonb then return jsonb_build_object('error','Registration is not ready yet. Please ask our staff.'); end if;

  select (q->>'no')::int into no_ from jsonb_array_elements(coalesce(st->'queue','[]')) q
   where (q->>'day')::int = d and q->>'phone' = ph limit 1;
  if no_ is not null then return jsonb_build_object('no',no_,'day',d,'existing',true); end if;

  select coalesce(max((q->>'no')::int),0) into floor_ from jsonb_array_elements(coalesce(st->'queue','[]')) q where (q->>'day')::int = d;
  if floor_ >= 1500 then return jsonb_build_object('error','Registration is full. Please ask our staff.'); end if;
  no_ := greatest(floor_, coalesce((st->'qno'->>d::text)::int, 0)) + 1;
  st := jsonb_set(st, '{qno}', coalesce(st->'qno','{}') || jsonb_build_object(d::text, no_));

  select coalesce(max((b->>'to')::int),0) into last_to from jsonb_array_elements(coalesce(st->'batches','[]')) b where (b->>'day')::int = d;
  late := no_ <= last_to;
  at_ := (array['Thu 17 Dec','Fri 18 Dec','Sat 19 Dec','Sun 20 Dec'])[d+1] || ' ' || to_char(now() at time zone 'Asia/Kuala_Lumpur','HH24:MI');
  reg := jsonb_build_object('day',d,'no',no_,'name',nm,'phone',ph,'email',em,'address',ad,'area',ar,'at',at_,
          'status', case when late then 'called' else 'waiting' end);
  if late then reg := reg || jsonb_build_object('calledAt',at_); end if;
  st := jsonb_set(st, '{queue}', coalesce(st->'queue','[]') || reg);

  -- A public form never overwrites details staff already have; it only fills blanks.
  cur := coalesce(st->'customers'->ph, '{}'::jsonb);
  cur := jsonb_build_object('name',nm,'email',em,'address',ad,'area',ar,'createdAt',at_)
         || coalesce((select jsonb_object_agg(key,value) from jsonb_each(cur) where value not in ('null'::jsonb,'""'::jsonb)),'{}'::jsonb)
         || jsonb_build_object('phone',ph,'updatedAt',at_,'sources',
              case when coalesce(cur->'sources','[]') ? 'Clearance QR' then cur->'sources'
                   else coalesce(cur->'sources','[]') || '["Clearance QR"]'::jsonb end);
  st := jsonb_set(st, '{customers}', coalesce(st->'customers','{}') || jsonb_build_object(ph, cur));

  update clearance_state set data = st, version = version + 1, updated_at = now(), updated_by = 'queue page' where id='trial';
  return jsonb_build_object('no',no_,'day',d,'existing',false);
end $$;

-- What the customer's phone may see: their number, its status and the numbers being called. No personal data.
create or replace function public.clearance_queue_status(p_phone text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare d integer := clearance_queue_day(); ph text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g');
  st jsonb; q jsonb; b jsonb; s text;
begin
  if d is null then return null; end if;
  if ph ~ '^60' then ph := '0' || substr(ph,3); end if;
  select data into st from clearance_state where id='trial';
  select x into q from jsonb_array_elements(coalesce(st->'queue','[]')) x where (x->>'day')::int=d and x->>'phone'=ph limit 1;
  if q is null then return null; end if;
  select x into b from jsonb_array_elements(coalesce(st->'batches','[]')) with ordinality t(x,i) where (x->>'day')::int=d order by i desc limit 1;
  s := coalesce(q->>'status','waiting');
  if exists (select 1 from jsonb_array_elements(coalesce(st->'sales','[]')) x where (x->>'day')::int=d and x->>'queue'=q->>'no') then s := 'served'; end if;
  return jsonb_build_object('no',(q->>'no')::int,'status',s,'from',b->'from','to',b->'to');
end $$;

revoke all on function public.clearance_queue_day() from public, anon, authenticated;
revoke all on function public.register_clearance_queue(text,text,text,text,text,boolean) from public;
revoke all on function public.clearance_queue_status(text) from public;
grant execute on function public.register_clearance_queue(text,text,text,text,text,boolean) to anon, authenticated;
grant execute on function public.clearance_queue_status(text) to anon, authenticated;
