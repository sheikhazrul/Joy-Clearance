-- QR registration (tent /q and showroom /s): email is optional. A filled-in email must still be valid.
-- Postcode was never checked here. Only the email check changes; stops if the expected line is not found.
do $$
declare f regprocedure; d text; n text;
begin
  foreach f in array array[
    'public.register_clearance_queue(text,text,text,text,text,boolean)'::regprocedure,
    'public.register_showroom_customer(text,text,text,text,text,text,boolean)'::regprocedure] loop
    d := pg_get_functiondef(f);
    if position('if em <> '''' and (em !~' in d) > 0 then continue; end if;
    n := replace(d,
      $q$if em !~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' or length(em) > 120 then return jsonb_build_object('error','Key in a valid email.'); end if;$q$,
      $q$if em <> '' and (em !~ '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' or length(em) > 120) then return jsonb_build_object('error','Key in a valid email, or leave it blank.'); end if;$q$);
    if n = d then raise exception 'email check not found in %', f; end if;
    execute n;
  end loop;
end $$;
