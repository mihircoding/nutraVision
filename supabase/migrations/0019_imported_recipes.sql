-- Where an imported recipe is from, and its ingredients that aren't counted in its nutrition ("salt to taste").
-- Only the link and those lines: the site's steps and photos stay on the site.
-- The rules of saved_meals (migration 0013) apply: only the owner reads them, and they go with the account.
-- Run this before or after installing an app version that uses it: without it a recipe is saved without the two.
-- Older versions keep working, and it's safe to run twice.

alter table saved_meals
  add column if not exists source_url text check (source_url ~ '^https://[^[:space:]]+$' and char_length(source_url) <= 2000),
  add column if not exists not_counted jsonb check (octet_length(not_counted::text) <= 100000
    and case when not_counted is null then true
      when jsonb_typeof(not_counted) = 'array' then jsonb_array_length(not_counted) <= 100 else false end);

grant update (source_url, not_counted) on saved_meals to authenticated;
