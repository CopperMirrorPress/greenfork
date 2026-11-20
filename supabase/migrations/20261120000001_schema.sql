-- GreenFork schema: restaurants, self-certification applications, diner recommendations,
-- +1 votes, per-user profiles, and admins. Row-level security is on for every table.

-- ---------- admins ----------
-- Admin rights come from this table only. An email listed in admin_emails becomes an admin
-- automatically when that person signs up, and only once they have confirmed the address.
create table public.admin_emails (email text primary key);
create table public.admins (user_id uuid primary key references auth.users(id) on delete cascade);
alter table public.admin_emails enable row level security;
alter table public.admins enable row level security;
-- no policies: neither table is readable or writable from the app

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.admins a join auth.users u on u.id = a.user_id
    where a.user_id = (select auth.uid()) and u.email_confirmed_at is not null
  );
$$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- ---------- profiles ----------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default '',
  zip text not null default '',
  phone text not null default '',
  prefs jsonb not null default '{}'::jsonb,       -- which pillars the diner cares about
  saved text[] not null default '{}',             -- saved restaurant ids
  location text not null default '',
  bookings jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
create policy "read own profile"   on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy "insert own profile" on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy "update own profile" on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, name, zip, phone)
  values (new.id,
          coalesce(new.raw_user_meta_data->>'name', ''),
          coalesce(new.raw_user_meta_data->>'zip', ''),
          coalesce(new.raw_user_meta_data->>'phone', ''))
  on conflict (id) do nothing;
  if exists (select 1 from public.admin_emails where lower(email) = lower(new.email)) then
    insert into public.admins (user_id) values (new.id) on conflict do nothing;
  end if;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.touch_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;
create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ---------- restaurants ----------
create table public.restaurants (
  id text primary key,                              -- slug, e.g. daisies-chicago
  name text not null,
  type text not null default 'Restaurant' check (type in ('Restaurant','Café','Bakery')),
  metro text not null default '',                  -- one of the launch metros, e.g. 'Chicago, IL'
  city text not null default '',
  hood text not null default '',
  addr text not null default '',
  cuisine text not null default '',
  price text not null default '',
  web text not null default '',
  about text not null default '',
  -- pillar scores, each 0-3: footprint, sourcing, neighborhood, workplace, certified
  s jsonb not null default '{"footprint":0,"sourcing":0,"neighborhood":0,"workplace":0,"certified":0}'::jsonb,
  total int generated always as (
    coalesce((s->>'footprint')::int,0) + coalesce((s->>'sourcing')::int,0) + coalesce((s->>'neighborhood')::int,0)
    + coalesce((s->>'workplace')::int,0) + coalesce((s->>'certified')::int,0)) stored,
  feeds boolean not null default false,            -- Feeds the Community bonus badge
  certs text[] not null default '{}',
  ev jsonb not null default '{}'::jsonb,           -- evidence text per pillar
  sources jsonb not null default '[]'::jsonb,      -- [{title,url}] for public-research listings
  heritage text[] not null default '{}',           -- owner-claimed only, never assigned by GreenFork
  verified boolean not null default false,
  source text not null default 'public-research' check (source in ('public-research','self-certified')),
  status text not null default 'live' check (status in ('live','hidden')),
  premium boolean not null default false,
  spotlight jsonb,
  photo text,
  rating numeric(2,1),
  reviews int,
  researched_at date,
  open_check text not null default '',
  claimed_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index restaurants_metro_idx on public.restaurants (metro) where status = 'live';
alter table public.restaurants enable row level security;
create policy "anyone reads live listings" on public.restaurants for select to anon, authenticated
  using (status = 'live' or (select public.is_admin()));
create policy "admins insert listings" on public.restaurants for insert to authenticated with check ((select public.is_admin()));
create policy "admins update listings" on public.restaurants for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "admins delete listings" on public.restaurants for delete to authenticated using ((select public.is_admin()));
create trigger restaurants_touch before update on public.restaurants
  for each row execute function public.touch_updated_at();

-- ---------- applications (restaurant self-certification) ----------
create table public.applications (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  entry jsonb not null,                            -- everything the restaurant submitted (checks, practices, contact...)
  claim_of text references public.restaurants(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','approved','needs-info','declined')),
  note text not null default '',                   -- reviewer note shown to the applicant
  reviewed_s jsonb,                                -- scores as approved by the reviewer
  restaurant_id text references public.restaurants(id) on delete set null,
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create index applications_owner_idx on public.applications (owner);
alter table public.applications enable row level security;
create policy "owner or admin reads applications" on public.applications for select to authenticated
  using (owner = (select auth.uid()) or (select public.is_admin()));
create policy "signed-in users submit applications" on public.applications for insert to authenticated
  with check (owner = (select auth.uid()));
create policy "owner edits open applications, admin reviews" on public.applications for update to authenticated
  using ((owner = (select auth.uid()) and status in ('pending','needs-info')) or (select public.is_admin()))
  with check (owner = (select auth.uid()) or (select public.is_admin()));
create policy "admins delete applications" on public.applications for delete to authenticated using ((select public.is_admin()));

-- Applicants can only submit or resubmit; review fields are reviewer-only.
create or replace function public.guard_application()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if public.is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.status := 'pending'; new.note := ''; new.reviewed_s := null; new.restaurant_id := null;
    new.reviewed_at := null; new.submitted_at := now(); new.owner := auth.uid();
  else
    new.owner := old.owner; new.note := old.note; new.reviewed_s := old.reviewed_s;
    new.restaurant_id := old.restaurant_id; new.reviewed_at := old.reviewed_at;
    new.status := 'pending'; new.submitted_at := now();
  end if;
  return new;
end $$;
create trigger applications_guard before insert or update on public.applications
  for each row execute function public.guard_application();

-- ---------- recommendations from diners ----------
create table public.recs (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  owner_name text not null default '',             -- first name only, shown as "recommended by"
  name text not null,
  hood text not null default '',
  city text not null,
  web text not null default '',
  why text not null default '',
  rel text not null default '',                    -- diner / staff / owner
  pillars text[] not null default '{}',
  status text not null default 'open' check (status in ('open','invited','listed','dismissed')),
  votes int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.recs enable row level security;
create policy "anyone reads recommendations" on public.recs for select to anon, authenticated using (true);
create policy "signed-in users recommend" on public.recs for insert to authenticated with check (owner = (select auth.uid()));
create policy "admins update recommendations" on public.recs for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "owner or admin deletes recommendations" on public.recs for delete to authenticated
  using (owner = (select auth.uid()) or (select public.is_admin()));

create or replace function public.guard_rec()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.owner := auth.uid(); new.status := 'open'; new.votes := 0; new.created_at := now();
  new.owner_name := coalesce((select split_part(p.name, ' ', 1) from public.profiles p where p.id = auth.uid()), '');
  return new;
end $$;
create trigger recs_guard before insert on public.recs
  for each row execute function public.guard_rec();

-- ---------- +1 votes on recommendations ----------
create table public.votes (
  rec_id uuid not null references public.recs(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (rec_id, user_id)
);
create index votes_user_idx on public.votes (user_id);
alter table public.votes enable row level security;
create policy "read own votes" on public.votes for select to authenticated using (user_id = (select auth.uid()));
create policy "cast own vote" on public.votes for insert to authenticated with check (user_id = (select auth.uid()));
create policy "remove own vote" on public.votes for delete to authenticated using (user_id = (select auth.uid()));

create or replace function public.count_vote()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then update public.recs set votes = votes + 1 where id = new.rec_id;
  else update public.recs set votes = greatest(votes - 1, 0) where id = old.rec_id; end if;
  return null;
end $$;
create trigger votes_count after insert or delete on public.votes
  for each row execute function public.count_vote();

-- trigger functions are not callable from the API
revoke execute on function public.handle_new_user(), public.guard_application(), public.guard_rec(), public.count_vote(), public.touch_updated_at() from public, anon, authenticated;

insert into public.admin_emails (email) values ('hello@coppermirrorpress.com');
