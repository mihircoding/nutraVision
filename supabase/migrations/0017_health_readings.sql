-- Blood pressure and blood sugar readings from Apple Health, next to the ones typed in the app. Who may read and change
-- them stays as in 0006: the person themselves, and doctors they share with (reading only).
-- Run this before installing an app version that uses it. Older versions keep working, and it's safe to run twice.

alter table vital_logs
  add column if not exists source text not null default 'manual' check (source in ('manual', 'healthkit')),
  -- The app or device that wrote it to Apple Health, such as "OMRON connect", so a doctor can judge the number.
  add column if not exists source_name text check (char_length(source_name) <= 100),
  -- Apple Health's id for it: the same reading is stored once, and goes when it's deleted there.
  add column if not exists healthkit_uuid text check (char_length(healthkit_uuid) <= 64);

-- Not a partial index: the app's upsert names these two columns, which needs a plain one. Typed readings have no id, and
-- any number of those is fine.
create unique index if not exists vital_logs_healthkit_idx on vital_logs (user_id, healthkit_uuid);
