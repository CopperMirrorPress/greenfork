-- covering indexes for foreign keys (Supabase performance advisor)
create index if not exists applications_claim_of_idx on public.applications (claim_of);
create index if not exists applications_restaurant_id_idx on public.applications (restaurant_id);
create index if not exists recs_owner_idx on public.recs (owner);
create index if not exists restaurants_claimed_by_idx on public.restaurants (claimed_by);
