-- Weekdays with a higher calorie goal, and how calories and carbs are split over the meals:
--   {"higher_days": {"days": [2, 4], "extra_kcal": 200}, "meal_split": {"kcal": {...}, "carbs": {...}}}
-- On the profile, so the rules there apply: people change their own, a doctor they share with can read it (the diary
-- and the calendar judge days by it), and it goes with the account. The app ignores anything in it that makes no sense.
-- Run this before installing an app version that uses it. Older versions keep working, and it's safe to run twice.

alter table profiles
  add column if not exists goal_settings jsonb not null default '{}'
    check (jsonb_typeof(goal_settings) = 'object' and length(goal_settings::text) <= 2000);
