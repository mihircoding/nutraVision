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
   Step 3 now also has ten database commands. Until you run the first, a doctor you verified can change their name and stay verified. Until
   you run the second, potassium and phosphorus aren't saved. Until you run the third, doctors' sign-in codes aren't enforced and views
   aren't recorded. Until you run the fourth, the community says it isn't available yet. **New on 2 January:** the last six turn on favorites and saved meals, the meal planner, fasting with
   water goals and body measurements, goals by weekday or meal, readings from Apple Health, and links of imported recipes. Step 3 also turns on the menu scan and describing a meal in words.

## Before you publish

6. **Work through [app-store/submission.md](app-store/submission.md)** in order. Start with Apple's organization account: it takes longest.
7. **On the Mac,** `scripts/check-release.sh` says what is still missing. Then `scripts/release-to-app-store.sh` builds the app, and with
   `--upload` sends it to App Store Connect. Nothing is published until you submit it there.
   **TestFlight first:** `scripts/release-to-app-store.sh --testflight` sends a build that only your own team can install.
8. **Try it on a real iPhone:** [TEST-ON-MAC.md](TEST-ON-MAC.md). The camera and voice don't work in a simulator.
9. **Meta glasses:** the test build and its tests are in [GLASSES.md](GLASSES.md). Don't promise glasses to App Store users yet: Meta's guide
   still says apps with its SDK can't be published there. Ask Meta.
10. **Ask a clinician to check the pregnancy limits** (new on 1 January): blood pressure from 160/110 is an emergency, from 140/90 is a call to
    the doctor the same day, and the blood sugar goals are under 95 before meals, 140 after one hour and 120 after two.
11. **Check the community's reports every day,** about 5 minutes: [COMMUNITY.md](COMMUNITY.md). Nothing alerts you, and the app promises an
    answer within 24 hours. If you can't do that, tell Claude to leave the community out of version 1.
12. **Ask a dietitian to check the recipes** before launch: the low-FODMAP amounts, the kidney limits per serving (meals up to 400 mg sodium,
    550 mg potassium, 250 mg phosphorus), the IBD choices, and every tip.
    New on 2 January: 32 more recipes, mostly for kidney disease. With kidney disease and diabetes, much of the energy comes from oil, and
    protein is about 41 to 57 g a day, too little for most people on dialysis (the planner says so). Ask about both. Cook a few too: times and yields are estimates.
13. **The how-to video** uses drawn copies of most screens. To film the real ones, send Claude screenshots from your iPhone:
    [videos/how-to/README.md](../videos/how-to/README.md).

14. **Try the widgets' signing before the first upload:** run `scripts/install-on-iphone.sh` once. The widgets have an Apple ID of their own, which
    Xcode normally registers by itself. If it can't, the script prints the steps.
15. **Try importing one real MyFitnessPal file** (More > Import history) before you mention the import to anyone. Its column names couldn't be
    confirmed; if they don't match, you can pick the columns by hand.
16. **Ask a clinician to check the fasting timer's rules** too: who isn't offered it, and who is told to ask their doctor first. And the limits of **Check my calorie
    target**: it suggests at most 100 kcal at a time, never under the safe minimum, and not with heart, kidney or liver disease.
    Also ask which carb limit per meal to use for diabetes: the food rating turns red above 45 g, while the diabetes page says 45 to 60 g.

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
