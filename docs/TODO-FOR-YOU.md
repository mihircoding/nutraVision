# What only you can do

Written 2026-12-30. Each item needs your password, your money, your phone or your decision, so Claude stopped there and worked on other things. The full publishing checklist is [app-store/submission.md](app-store/submission.md).

## First, about 15 minutes

1. ~~Set a new demo password.~~ **Done 30 December.** Keep it somewhere safe: Apple's reviewers need it. The unused Gemini key is gone and the GitHub secrets are saved.

2. **Merge [the pull request](https://github.com/mihircoding/nutraVision/pull/1) into `main`.** Supabase's Free plan pauses a project after about a week of little use, and then nobody can sign in. The check that prevents this only runs from `main`.

3. **Check your Anthropic credit** at console.anthropic.com. Photo scans stop working when it runs out.

4. **Get a free USDA key** at api.data.gov/signup, then run `npx supabase secrets set FDC_API_KEY=<key>`. Until then, food search uses a shared demo key that allows few searches an hour, so it will fail once several people use the app.

5. **Update the live food search** with steps 1 to 3 in [TEST-ON-MAC.md](TEST-ON-MAC.md). Until then, some branded foods show about four times
   their real calories (their USDA entry has kilojoules in the calorie field), and short barcodes such as those on soda cans aren't found.
   Do it even if you updated it before, and only from the folder in step 1: older code brings the wrong calories back.
   **New on 31 December, so run it again:** it also closes two ways to run up your costs (AI scans without a daily limit from a deleted
   account, and food searches by people who aren't signed in), and stops photo scans from showing 0 sodium when the database doesn't know it.
   Step 3 now also has three database commands. Until you run the first, a doctor you verified can change their name and stay verified. Until
   you run the second, potassium and phosphorus aren't saved. Until you run the third, doctors' sign-in codes aren't enforced and views
   aren't recorded.

## Before you publish

6. **Privacy policy.** Accept Supabase's data processing agreement and check that Anthropic's commercial terms cover your account. Then remove `[CONFIRM_DATA_AGREEMENTS]` and fill in `[EFFECTIVE_DATE]`.
7. **Turn on the website:** repo Settings > Pages > Source: GitHub Actions. Apple requires the privacy and support links to load.
8. **Supabase settings:** turn off *Write audit logs to the database* (it keeps the emails of deleted accounts), add an email provider (custom SMTP), and add `nutravision://auth/reset` to the redirect URLs. Password reset doesn't work without that last one.
9. **Apple:** an organization developer account ($99 a year), the App Store listing, the age rating and the medical device question.
10. **Try it on a real iPhone** with a Mac: [TEST-ON-MAC.md](TEST-ON-MAC.md) has the setup and the 10 tests that matter most. The camera and voice don't work in a simulator.
11. **Upload the app from a Mac** with Xcode 26 or later.

## Good to know

- **A doctor lost their sign-in codes?** Check that it's really them, by phone, then use `supabase/admin/reset_second_step.sql`.
- **Two-step sign-in** needs the TOTP (authenticator app) option on in Supabase: Authentication > Multi-Factor. Check it once.

## Decide

- **The explainer video** in `videos/nutravision-explainer` spends a scene on Meta glasses, which version 1 doesn't support. Cut or change that
  scene before you post it.
- **Selling to clinics and people.** [SELLING.md](SELLING.md) has the order I'd do it in, what each needs, and the features still missing. The two
  big ones: a clinic's patients need signed HIPAA agreements and paid hosting, and an FDA lawyer should look at the warnings before you charge.
- **Time zones.** A doctor sees a patient's days in the doctor's own time zone, and the app says so. If your doctors and patients live in different zones, tell Claude to store each patient's zone. That needs a small database change, which needs your OK.
- **Backups.** The Free plan has none. If the database is lost, so is everyone's diary.
- **FSA/HSA.** The app is free, so there's nothing to reimburse yet. Before you charge people, read [FSA-HSA.md](FSA-HSA.md): no one can
  approve an app for it, but a paid plan for a diagnosed condition can qualify with a doctor's letter.
