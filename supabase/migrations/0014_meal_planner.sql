-- The weekly meal planner: what someone means to eat, by day and meal. Private: unlike the diary, doctors can't read it.
-- Run this before installing an app version that uses it. Older versions keep working, and it's safe to run twice.

create table if not exists meal_plan_entries (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  user_id uuid not null references profiles on delete cascade,
  day date not null,  -- the person's own calendar day
  meal text not null check (meal in ('breakfast', 'lunch', 'dinner', 'snack')),
  name text not null check (char_length(name) between 1 and 200),
  servings numeric not null default 1 check (servings > 0 and servings <= 50),
  -- Where it came from: 'recipe:<id>' for one of the app's recipes; null = typed in.
  source_ref text check (char_length(source_ref) <= 200),
  -- Nutrition of one serving, with the diary's column names as keys; null = not known.
  per_serving jsonb check (jsonb_typeof(per_serving) = 'object' and char_length(per_serving::text) <= 1000),
  -- Logged to the diary, under this entry's id, so that it can't be logged twice.
  eaten boolean not null default false
);
create index if not exists meal_plan_entries_user_day_idx on meal_plan_entries (user_id, day);

alter table meal_plan_entries enable row level security;
drop policy if exists meal_plan_entries_own on meal_plan_entries;
create policy meal_plan_entries_own on meal_plan_entries for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

revoke all on meal_plan_entries from anon, authenticated;
grant select, insert, delete on meal_plan_entries to authenticated;
grant update (day, meal, name, servings, per_serving, eaten) on meal_plan_entries to authenticated;
