-- A fasting timer, a water goal with the person's own drink sizes, and body measurements. Progress photos are not here:
-- they stay on the iPhone. Older app versions keep working, and it's safe to run twice.

-- A fast without `ended_at` is running, or ran to its planned end. Nothing longer than 16 hours can be stored.
create table if not exists fasts (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  user_id uuid not null references profiles on delete cascade,
  started_at timestamptz not null,
  fast_hours integer not null check (fast_hours in (12, 14, 16)),
  ended_at timestamptz,
  -- A second to spare, because the app rounds times.
  check (ended_at is null or extract(epoch from ended_at - started_at) between 0 and fast_hours * 3600 + 1)
);
create index if not exists fasts_user_started_idx on fasts (user_id, started_at);

-- One row per person. A fluid limit (profiles.fluid_limit_ml) always comes before the goal.
create table if not exists water_settings (
  user_id uuid primary key references profiles on delete cascade,
  goal_ml integer check (goal_ml between 500 and 4000),
  sizes_ml integer[] not null default '{150,250,500}' check (
    cardinality(sizes_ml) between 1 and 6 and array_position(sizes_ml, null) is null
    and 10 <= all (sizes_ml) and 2000 >= all (sizes_ml))
);

-- Centimeters, or percent for body fat.
create table if not exists body_measurements (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  user_id uuid not null references profiles on delete cascade,
  measured_at timestamptz not null,
  kind text not null check (kind in ('waist', 'hip', 'chest', 'arm', 'thigh', 'neck', 'body_fat')),
  value numeric not null,
  check (case when kind = 'body_fat' then value between 2 and 75 else value between 10 and 300 end)
);
create index if not exists body_measurements_user_measured_idx on body_measurements (user_id, measured_at);

alter table fasts enable row level security;
alter table water_settings enable row level security;
alter table body_measurements enable row level security;

drop policy if exists fasts_own on fasts;
create policy fasts_own on fasts for all using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists water_settings_own on water_settings;
create policy water_settings_own on water_settings for all using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists body_measurements_own on body_measurements;
create policy body_measurements_own on body_measurements for all using (user_id = auth.uid()) with check (user_id = auth.uid());
-- Accepted doctors read measurements. Fasts have no such rule on purpose: they are private.
drop policy if exists body_measurements_doctor on body_measurements;
create policy body_measurements_doctor on body_measurements for select using (is_doctor_of(user_id));

revoke all on fasts, water_settings, body_measurements from anon, authenticated;
grant select, insert, delete on fasts, water_settings, body_measurements to authenticated;
grant update (started_at, ended_at) on fasts to authenticated;
grant update (goal_ml, sizes_ml) on water_settings to authenticated;
