-- Two-step sign-in for doctors, and a record of who opened a patient's records.
-- Run this before installing an app version that uses them. Older versions keep working, and it's safe to run twice.

-- ---------------------------------------------------------------- two-step sign-in

-- True unless this account has two-step sign-in on and this session hasn't entered the code: a stolen password alone
-- must not reach patients. Checked here, not only in the app, which someone could bypass. ('aal2' = both steps done.)
create or replace function second_step_done() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(current_setting('request.jwt.claims', true)::jsonb ->> 'aal', 'aal1') = 'aal2'
      or not exists (select 1 from auth.mfa_factors where user_id = auth.uid() and status = 'verified') $$;

revoke execute on function second_step_done() from public, anon;
grant execute on function second_step_done() to authenticated;

-- Every rule that lets a doctor read a patient goes through this function (0004).
create or replace function is_doctor_of(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from care_links l join profiles d on d.id = l.doctor_id
                 where l.doctor_id = auth.uid() and l.patient_id = p and l.status = 'accepted'
                   and d.verified_at is not null)
     and second_step_done() $$;

-- These also name patients. Restrictive: needed on top of the existing rules.
drop policy if exists care_links_second_step on care_links;
create policy care_links_second_step on care_links as restrictive for all to authenticated using (second_step_done());
drop policy if exists recommendations_second_step on recommendations;
create policy recommendations_second_step on recommendations as restrictive for all to authenticated using (second_step_done());

-- Changing a doctor's name or license takes away their verification (0009), and with it every patient.
drop policy if exists profiles_second_step on profiles;
create policy profiles_second_step on profiles as restrictive for update to authenticated using (second_step_done());

-- As in 0004, plus the second step.
create or replace function request_patient(patient_email text) returns care_links
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare
  pid uuid;
  link care_links;
begin
  if not second_step_done() then raise exception 'Enter your sign-in code first'; end if;
  if not exists (select 1 from profiles where id = auth.uid() and role = 'doctor') then
    raise exception 'Only doctors can send requests';
  end if;
  if not exists (select 1 from profiles where id = auth.uid() and verified_at is not null) then
    raise exception 'Your account is waiting for license verification';
  end if;
  select p.id into pid from profiles p join auth.users u on u.id = p.id
   where lower(u.email) = lower(trim(request_patient.patient_email)) and p.role = 'patient';
  if pid is null then raise exception 'No patient with that email'; end if;

  -- an accepted link is left alone; declined/revoked/pending are reset to pending
  insert into care_links (doctor_id, patient_id, patient_email, status)
  values (auth.uid(), pid, trim(request_patient.patient_email), 'pending')
  on conflict (doctor_id, patient_id) do update
    set status = 'pending', responded_at = null, patient_email = excluded.patient_email
    where care_links.status <> 'accepted';

  select * into link from care_links where doctor_id = auth.uid() and patient_id = pid;
  return link;
end $$;

-- As in 0002, plus the second step.
create or replace function delete_my_account() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if not second_step_done() then raise exception 'Enter your sign-in code first'; end if;
  delete from auth.users where id = auth.uid();
end $$;

-- ---------------------------------------------------------------- who opened a patient's records

-- Written by record_access() only. Nobody can change or remove an entry through the app; it goes when the patient
-- deletes their account. The name is kept, so an entry still makes sense after a doctor leaves.
-- The app reports each view. Someone calling the API directly could read without reporting, so this is a record for
-- patients and clinics, not proof that nothing else was read; the server's own request logs are the backstop.
create table if not exists access_log (
  id uuid primary key default gen_random_uuid(),
  viewed_at timestamptz not null default now(),
  patient_id uuid not null references profiles on delete cascade,
  doctor_id uuid references profiles on delete set null,
  doctor_name text not null,
  action text not null check (action in ('list', 'opened', 'summary', 'exported'))
);
create index if not exists access_log_patient_idx on access_log (patient_id, viewed_at desc);
create index if not exists access_log_doctor_idx on access_log (doctor_id);

alter table access_log enable row level security;
revoke all on access_log from anon, authenticated;
grant select on access_log to authenticated;
drop policy if exists access_log_patient on access_log;
create policy access_log_patient on access_log for select using (patient_id = auth.uid());

-- Records that the signed-in doctor looked at these patients; ones they have no access to are skipped.
-- The list counts once in 12 hours and the same page once in 10 minutes, so the record stays readable. Every export counts.
create or replace function record_access(patient_ids uuid[], what text) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into access_log (patient_id, doctor_id, doctor_name, action)
  select p.id, d.id, coalesce(nullif(trim(d.full_name), ''), 'A doctor'), what
    from (select distinct unnest(patient_ids) as id) p
    join profiles d on d.id = auth.uid()
   where is_doctor_of(p.id)
     and (what = 'exported' or not exists (
       select 1 from access_log l
        where l.patient_id = p.id and l.doctor_id = d.id and l.action = what
          and l.viewed_at > now() - case what when 'list' then interval '12 hours' else interval '10 minutes' end));
end $$;

revoke execute on function record_access(uuid[], text) from public, anon;
grant execute on function record_access(uuid[], text) to authenticated;
