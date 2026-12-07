-- A guest who changes their answer keeps the name they gave the first time.
create or replace function public.join_plan(p_token text, p_name text, p_status text, p_guest_key text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare pid uuid; mid uuid; nm text := left(trim(coalesce(p_name,'')), 40);
begin
  if p_status not in ('in','maybe','out') then raise exception 'bad status'; end if;
  select id into pid from public.plans where token = p_token;
  if pid is null then raise exception 'plan not found'; end if;
  if auth.uid() is not null then
    if nm = '' then nm := coalesce((select nullif(split_part(name,' ',1),'') from public.profiles where id = auth.uid()), 'Friend'); end if;
    insert into public.plan_members (plan_id, user_id, name, status) values (pid, auth.uid(), nm, p_status)
      on conflict (plan_id, user_id) do update set status = excluded.status returning id into mid;
  else
    if coalesce(length(p_guest_key),0) < 16 then raise exception 'guest key required'; end if;
    if nm = '' then nm := coalesce((select name from public.plan_members where plan_id = pid and guest_key = p_guest_key), ''); end if;
    if nm = '' then raise exception 'name required'; end if;
    if (select count(*) from public.plan_members where plan_id = pid) >= 40
       and not exists (select 1 from public.plan_members where plan_id = pid and guest_key = p_guest_key) then raise exception 'plan is full'; end if;
    insert into public.plan_members (plan_id, guest_key, name, status) values (pid, p_guest_key, nm, p_status)
      on conflict (plan_id, guest_key) do update set status = excluded.status, name = excluded.name returning id into mid;
  end if;
  return mid;
end $$;
revoke execute on function public.join_plan(text, text, text, text) from public;
grant execute on function public.join_plan(text, text, text, text) to anon, authenticated;
