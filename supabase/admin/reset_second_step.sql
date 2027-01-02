-- A doctor lost the phone with their sign-in codes. Run in the Supabase SQL editor.
-- First make sure it's really them, for example by calling the clinic on a number you already have: an email isn't
-- enough, since whoever stole their password may have their email too.

-- Turns two-step sign-in off for one account (replace the email). They can turn it on again in More.
-- delete from auth.mfa_factors where user_id = (select id from auth.users where email = lower('doctor@example.com'));
