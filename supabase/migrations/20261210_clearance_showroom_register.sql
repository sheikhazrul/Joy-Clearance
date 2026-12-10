-- Public showroom registration (page /s). Open any time. Saves to the same customer list, no queue number.
create or replace function public.register_showroom_customer(
  p_showroom text, p_name text, p_phone text, p_email text, p_address text, p_area text, p_consent boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  sr text := btrim(coalesce(p_showroom,''));
  ph text := regexp_replace(coalesce(p_phone,''), '\D', '', 'g');
  nm text := upper(btrim(coalesce(p_name,'')));
  em text := lower(btrim(coalesce(p_email,'')));
  ad text := btrim(coalesce(p_address,''));
  ar text := btrim(coalesce(p_area,''));
  st jsonb; cur jsonb;
  at_ text := to_char(now() at time zone 'Asia/Kuala_Lumpur','Dy DD Mon HH24:MI');
begin
  if sr not in ('Bangsar','Damansara Utama') then return jsonb_build_object('error','Pick the showroom you are at.'); end if;
  if ph ~ '^60' then ph := '0' || substr(ph,3); end if;
  if ph !~ '^01(1[0-9]{8}|[02-9][0-9]{7})$' then return jsonb_build_object('error','Key in a valid Malaysian mobile number.'); end if;
  if length(nm) < 2 or length(nm) > 80 then return jsonb_build_object('error','Full name is required.'); end if;
  if em !~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' or length(em) > 120 then return jsonb_build_object('error','Key in a valid email.'); end if;
  if length(ad) < 8 or length(ad) > 300 then return jsonb_build_object('error','Delivery address is required.'); end if;
  if ar = '' or length(ar) > 80 then return jsonb_build_object('error','Pick your area / state.'); end if;
  if not coalesce(p_consent,false) then return jsonb_build_object('error','Please tick the consent box.'); end if;

  select data into st from clearance_state where id='trial' for update;
  if st is null or st = '{}'::jsonb then return jsonb_build_object('error','Registration is not ready yet. Please ask our staff.'); end if;
  if not coalesce(st->'customers','{}') ? ph and (select count(*) from jsonb_object_keys(coalesce(st->'customers','{}'))) >= 5000 then
    return jsonb_build_object('error','Registration is full. Please ask our staff.'); end if;

  -- A public form never overwrites details staff already have; it only fills blanks. Showroom is where they are now.
  cur := coalesce(st->'customers'->ph, '{}'::jsonb);
  cur := jsonb_build_object('name',nm,'email',em,'address',ad,'area',ar,'createdAt',at_)
         || coalesce((select jsonb_object_agg(key,value) from jsonb_each(cur) where value not in ('null'::jsonb,'""'::jsonb)),'{}'::jsonb)
         || jsonb_build_object('phone',ph,'showroom',sr,'updatedAt',at_,'sources',
              case when coalesce(cur->'sources','[]') ? 'Showroom QR' then cur->'sources'
                   else coalesce(cur->'sources','[]') || '["Showroom QR"]'::jsonb end);
  st := jsonb_set(st, '{customers}', coalesce(st->'customers','{}') || jsonb_build_object(ph, cur));

  update clearance_state set data = st, version = version + 1, updated_at = now(), updated_by = 'showroom page' where id='trial';
  return jsonb_build_object('ok',true);
end $$;
revoke all on function public.register_showroom_customer(text,text,text,text,text,text,boolean) from public;
grant execute on function public.register_showroom_customer(text,text,text,text,text,text,boolean) to anon, authenticated;
