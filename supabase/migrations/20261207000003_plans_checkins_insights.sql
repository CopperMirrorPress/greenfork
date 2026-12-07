-- Plans with friends, "Did you go?" check-ins, listing activity for restaurant insights,
-- diner perks on listings, and Premium inquiries from the For Restaurants page.

-- ---------- diner perk on a listing ----------
alter table public.restaurants add column if not exists perk text not null default '';

-- ---------- plans ----------
create table public.plans (
  id uuid primary key default gen_random_uuid(),
  token text not null unique default encode(extensions.gen_random_bytes(9), 'hex'),  -- the shareable link code
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null default '',
  restaurant_id text not null references public.restaurants(id) on delete cascade,
  starts_at timestamptz,
  note text not null default '',
  created_at timestamptz not null default now()
);
create index plans_owner_idx on public.plans (owner);
create index plans_restaurant_idx on public.plans (restaurant_id);

create table public.plan_members (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.plans(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,      -- set for signed-in people
  guest_key text,                                                 -- secret kept in a guest's browser
  name text not null,
  status text not null default 'in' check (status in ('in','maybe','out')),
  created_at timestamptz not null default now(),
  unique (plan_id, user_id),
  unique (plan_id, guest_key)
);
create index plan_members_user_idx on public.plan_members (user_id);

create table public.plan_stops (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.plans(id) on delete cascade,
  restaurant_id text not null references public.restaurants(id) on delete cascade,
  added_by text not null default '',                              -- first name shown as "Added by"
  created_at timestamptz not null default now(),
  unique (plan_id, restaurant_id)
);
create index plan_stops_restaurant_idx on public.plan_stops (restaurant_id);

create table public.checkins (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid references public.plans(id) on delete set null,
  member_id uuid references public.plan_members(id) on delete set null,
  user_id uuid references auth.users(id) on delete set null,
  restaurant_id text not null references public.restaurants(id) on delete cascade,
  went boolean not null,
  still_open boolean,
  lived_up text check (lived_up in ('yes','mostly','no')),
  comment text not null default '' check (char_length(comment) <= 500),
  created_at timestamptz not null default now(),
  unique (plan_id, member_id)
);
create index checkins_restaurant_idx on public.checkins (restaurant_id);
create index checkins_user_idx on public.checkins (user_id);
create index checkins_member_idx on public.checkins (member_id);

-- anonymous activity counts for restaurant insights (no user ids stored)
create table public.listing_events (
  id bigint generated always as identity primary key,
  restaurant_id text not null references public.restaurants(id) on delete cascade,
  kind text not null check (kind in ('view','save','share','plan_add','website')),
  created_at timestamptz not null default now()
);
create index listing_events_idx on public.listing_events (restaurant_id, created_at);

create table public.premium_leads (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 120),
  email text not null check (email ~* '^\S+@\S+\.\S+$' and char_length(email) <= 200),
  business text not null check (char_length(business) between 1 and 160),
  city text not null default '' check (char_length(city) <= 120),
  website text not null default '' check (char_length(website) <= 300),
  notes text not null default '' check (char_length(notes) <= 1500),
  created_at timestamptz not null default now()
);

alter table public.plans enable row level security;
alter table public.plan_members enable row level security;
alter table public.plan_stops enable row level security;
alter table public.checkins enable row level security;
alter table public.listing_events enable row level security;
alter table public.premium_leads enable row level security;

-- Plans are read through the functions below (by link code). Direct table access:
create policy "owner creates plans" on public.plans for insert to authenticated with check (owner = (select auth.uid()));
create policy "owner reads plans" on public.plans for select to authenticated using (owner = (select auth.uid()) or (select public.is_admin()));
create policy "owner edits plans" on public.plans for update to authenticated using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy "owner deletes plans" on public.plans for delete to authenticated using (owner = (select auth.uid()));
create policy "admins read members" on public.plan_members for select to authenticated using ((select public.is_admin()));
create policy "admins read stops" on public.plan_stops for select to authenticated using ((select public.is_admin()));
create policy "admins read checkins" on public.checkins for select to authenticated using ((select public.is_admin()));
create policy "admins read events" on public.listing_events for select to authenticated using ((select public.is_admin()));
create policy "anyone sends a premium inquiry" on public.premium_leads for insert to anon, authenticated with check (true);
create policy "admins read premium inquiries" on public.premium_leads for select to authenticated using ((select public.is_admin()));

-- the plan creator joins their own plan automatically
create or replace function public.plan_created()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.plan_members (plan_id, user_id, name, status)
  values (new.id, new.owner, coalesce((select nullif(split_part(p.name,' ',1),'') from public.profiles p where p.id = new.owner), 'Host'), 'in');
  insert into public.listing_events (restaurant_id, kind) values (new.restaurant_id, 'plan_add');
  return new;
end $$;
create trigger plans_created after insert on public.plans for each row execute function public.plan_created();

-- ---------- functions used by the app (anyone holding a plan link can use them) ----------
create or replace function public.get_plan(p_token text, p_guest_key text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.plans; me uuid;
begin
  select * into p from public.plans where token = p_token;
  if not found then return null; end if;
  select id into me from public.plan_members m where m.plan_id = p.id
    and ((auth.uid() is not null and m.user_id = auth.uid()) or (p_guest_key is not null and m.guest_key = p_guest_key)) limit 1;
  return jsonb_build_object(
    'token', p.token, 'title', p.title, 'restaurant_id', p.restaurant_id, 'starts_at', p.starts_at, 'note', p.note,
    'is_owner', p.owner = auth.uid(), 'me', me,
    'host', (select name from public.plan_members m where m.plan_id = p.id and m.user_id = p.owner limit 1),
    'members', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status) order by m.created_at)
                         from public.plan_members m where m.plan_id = p.id), '[]'::jsonb),
    'stops', coalesce((select jsonb_agg(jsonb_build_object('restaurant_id', s.restaurant_id, 'added_by', s.added_by) order by s.created_at)
                       from public.plan_stops s where s.plan_id = p.id), '[]'::jsonb),
    'checked_in', exists (select 1 from public.checkins c where c.plan_id = p.id and c.member_id = me));
end $$;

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
    if nm = '' then raise exception 'name required'; end if;
    if (select count(*) from public.plan_members where plan_id = pid) >= 40 then raise exception 'plan is full'; end if;
    insert into public.plan_members (plan_id, guest_key, name, status) values (pid, p_guest_key, nm, p_status)
      on conflict (plan_id, guest_key) do update set status = excluded.status, name = excluded.name returning id into mid;
  end if;
  return mid;
end $$;

create or replace function public.suggest_stop(p_token text, p_restaurant_id text, p_guest_key text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare pid uuid; nm text;
begin
  select id into pid from public.plans where token = p_token;
  select m.name into nm from public.plan_members m where m.plan_id = pid
    and ((auth.uid() is not null and m.user_id = auth.uid()) or (p_guest_key is not null and m.guest_key = p_guest_key)) limit 1;
  if nm is null then raise exception 'join the plan first'; end if;
  if not exists (select 1 from public.restaurants where id = p_restaurant_id and status = 'live') then raise exception 'not found'; end if;
  if (select count(*) from public.plan_stops where plan_id = pid) >= 8 then raise exception 'too many stops'; end if;
  insert into public.plan_stops (plan_id, restaurant_id, added_by) values (pid, p_restaurant_id, nm) on conflict do nothing;
  insert into public.listing_events (restaurant_id, kind) values (p_restaurant_id, 'plan_add');
end $$;

create or replace function public.submit_checkin(p_token text, p_went boolean, p_still_open boolean, p_lived_up text, p_comment text, p_guest_key text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare p public.plans; mid uuid;
begin
  select * into p from public.plans where token = p_token;
  if not found then raise exception 'plan not found'; end if;
  select id into mid from public.plan_members m where m.plan_id = p.id
    and ((auth.uid() is not null and m.user_id = auth.uid()) or (p_guest_key is not null and m.guest_key = p_guest_key)) limit 1;
  if mid is null then raise exception 'join the plan first'; end if;
  if p.starts_at is not null and p.starts_at > now() then raise exception 'plan has not happened yet'; end if;
  insert into public.checkins (plan_id, member_id, user_id, restaurant_id, went, still_open, lived_up, comment)
  values (p.id, mid, auth.uid(), p.restaurant_id, p_went, p_still_open, nullif(p_lived_up,''), left(coalesce(p_comment,''),500))
  on conflict (plan_id, member_id) do update set went = excluded.went, still_open = excluded.still_open,
    lived_up = excluded.lived_up, comment = excluded.comment, created_at = now();
end $$;

-- plans the signed-in person hosts or joined
create or replace function public.my_plans()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x order by x->>'starts_at' desc nulls last), '[]'::jsonb) from (
    select jsonb_build_object('token', p.token, 'title', p.title, 'restaurant_id', p.restaurant_id, 'starts_at', p.starts_at,
      'is_owner', p.owner = auth.uid(),
      'going', (select count(*) from public.plan_members m2 where m2.plan_id = p.id and m2.status = 'in'),
      'checked_in', exists (select 1 from public.checkins c where c.plan_id = p.id and c.member_id = m.id)) x
    from public.plans p join public.plan_members m on m.plan_id = p.id and m.user_id = auth.uid()
    where auth.uid() is not null and m.status <> 'out'
    limit 100) t;
$$;

-- anonymous activity logging
create or replace function public.log_event(p_restaurant_id text, p_kind text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_kind not in ('view','save','share','website') then return; end if;
  insert into public.listing_events (restaurant_id, kind)
  select id, p_kind from public.restaurants where id = p_restaurant_id and status = 'live';
end $$;

-- public crowd signal on a listing
create or replace function public.listing_social(p_restaurant_id text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'went', (select count(*) from public.checkins where restaurant_id = p_restaurant_id and went),
    'lived_up', (select count(*) from public.checkins where restaurant_id = p_restaurant_id and lived_up in ('yes','mostly')),
    'rated', (select count(*) from public.checkins where restaurant_id = p_restaurant_id and lived_up is not null),
    'plans', (select count(*) from public.listing_events where restaurant_id = p_restaurant_id and kind = 'plan_add'));
$$;

-- insights for the restaurant that claimed the listing (or an admin)
create or replace function public.restaurant_insights(p_restaurant_id text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare since timestamptz := now() - interval '30 days';
begin
  if not (public.is_admin() or exists (select 1 from public.restaurants where id = p_restaurant_id and claimed_by = auth.uid())) then
    raise exception 'not allowed';
  end if;
  return jsonb_build_object(
    'views', (select count(*) from public.listing_events where restaurant_id = p_restaurant_id and kind = 'view' and created_at >= since),
    'saves', (select count(*) from public.listing_events where restaurant_id = p_restaurant_id and kind = 'save' and created_at >= since),
    'shares', (select count(*) from public.listing_events where restaurant_id = p_restaurant_id and kind = 'share' and created_at >= since),
    'website', (select count(*) from public.listing_events where restaurant_id = p_restaurant_id and kind = 'website' and created_at >= since),
    'plan_adds', (select count(*) from public.listing_events where restaurant_id = p_restaurant_id and kind = 'plan_add' and created_at >= since),
    'checkins', (select count(*) from public.checkins where restaurant_id = p_restaurant_id and went and created_at >= since),
    'lived_up', (select count(*) from public.checkins where restaurant_id = p_restaurant_id and lived_up in ('yes','mostly') and created_at >= since),
    'rated', (select count(*) from public.checkins where restaurant_id = p_restaurant_id and lived_up is not null and created_at >= since),
    'closed_reports', (select count(*) from public.checkins where restaurant_id = p_restaurant_id and still_open = false and created_at >= since),
    'comments', coalesce((select jsonb_agg(jsonb_build_object('text', comment, 'lived_up', lived_up, 'at', created_at) order by created_at desc)
                 from (select * from public.checkins where restaurant_id = p_restaurant_id and comment <> '' order by created_at desc limit 10) c), '[]'::jsonb));
end $$;

revoke execute on function public.plan_created(), public.get_plan(text, text), public.join_plan(text, text, text, text),
  public.suggest_stop(text, text, text), public.submit_checkin(text, boolean, boolean, text, text, text), public.log_event(text, text),
  public.listing_social(text), public.my_plans(), public.restaurant_insights(text) from public, anon, authenticated;
grant execute on function public.get_plan(text, text), public.join_plan(text, text, text, text), public.suggest_stop(text, text, text),
  public.submit_checkin(text, boolean, boolean, text, text, text), public.log_event(text, text), public.listing_social(text) to anon, authenticated;
grant execute on function public.my_plans(), public.restaurant_insights(text) to authenticated;
