-- Favorite foods, saved meals and the person's own recipes.
-- Run this before installing an app version that uses them. Older versions keep working, and it's safe to run twice.
--
-- Foods are kept as a copy (SavedFood in the app), so changing a saved meal never touches the diary, and deleting an own
-- food never breaks a meal. A nutrient that a food doesn't list, like potassium, is left out of the copy instead of being 0.
-- Only the owner reads these, not their doctor: what was eaten is in the diary.

create table if not exists favorite_foods (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  user_id uuid not null references profiles on delete cascade,
  food jsonb not null check (jsonb_typeof(food) = 'object' and octet_length(food::text) <= 10000
    and char_length(coalesce(food ->> 'name', '')) between 1 and 500)
);
-- One star per food, also when it's tapped on two phones.
create unique index if not exists favorite_foods_once_idx on favorite_foods
  (user_id, md5(lower(food ->> 'name') || chr(31) || lower(coalesce(food ->> 'brand', ''))));

create table if not exists saved_meals (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  user_id uuid not null references profiles on delete cascade,
  kind text not null check (kind in ('meal', 'recipe')),
  name text not null check (char_length(name) between 1 and 120),
  servings numeric not null default 1 check (servings > 0 and servings <= 1000),  -- how many a recipe makes
  items jsonb not null check (octet_length(items::text) <= 300000
    and case when jsonb_typeof(items) = 'array' then jsonb_array_length(items) between 1 and 100 else false end)
);
create index if not exists saved_meals_user_idx on saved_meals (user_id);

alter table favorite_foods enable row level security;
alter table saved_meals enable row level security;
revoke all on favorite_foods, saved_meals from anon, authenticated;
grant select, insert, delete on favorite_foods to authenticated;
grant select, insert, delete on saved_meals to authenticated;
grant update (kind, name, servings, items) on saved_meals to authenticated;

drop policy if exists favorite_foods_own on favorite_foods;
create policy favorite_foods_own on favorite_foods for all using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists saved_meals_own on saved_meals;
create policy saved_meals_own on saved_meals for all using (user_id = auth.uid()) with check (user_id = auth.uid());
