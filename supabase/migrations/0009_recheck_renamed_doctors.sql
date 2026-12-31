-- A verified doctor who changes their name or specialty has to be checked again, as with the license number (0004).
-- Patients decide whom to trust by these, and a doctor could change them after the check by calling the API directly.
-- Until verified again they can't see patients or send requests. Accounts that already exist keep their status.

create or replace function guard_verification() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user in ('authenticated', 'anon') then
    if tg_op = 'INSERT' then
      new.verified_at := null;
    elsif new.verified_at is distinct from old.verified_at then
      raise exception 'Only an administrator can change verification';
    elsif (new.full_name, new.specialty, new.license_number)
          is distinct from (old.full_name, old.specialty, old.license_number) then
      new.verified_at := null;
    end if;
  end if;
  return new;
end $$;
