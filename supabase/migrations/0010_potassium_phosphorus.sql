-- Potassium and phosphorus, which kidney patients count. Null = not listed for that food, which is not the same as 0.
-- Run this before installing an app version that sends them. Older versions keep working, and it's safe to run twice.

alter table food_logs
  add column if not exists potassium_mg numeric check (potassium_mg >= 0),
  add column if not exists phosphorus_mg numeric check (phosphorus_mg >= 0);

alter table custom_foods
  add column if not exists potassium_mg numeric check (potassium_mg >= 0),
  add column if not exists phosphorus_mg numeric check (phosphorus_mg >= 0);

-- Set by the patient from what their care team told them; null = no limit. There is no safe default for everyone.
alter table profiles
  add column if not exists potassium_limit_mg numeric check (potassium_limit_mg > 0),
  add column if not exists phosphorus_limit_mg numeric check (phosphorus_limit_mg > 0);
