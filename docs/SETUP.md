# NutraVision owner setup

1. **Supabase project.** Create one at supabase.com. In Authentication > Providers > Email, turn off
   "Confirm email" (demo only).
2. **API keys.** Create a USDA FoodData Central key (api.data.gov) and an Anthropic API key.
3. **Link and push the database** (Supabase CLI):
   ```
   supabase init            # once, if supabase/config.toml is missing
   supabase link --project-ref <ref>
   supabase db push
   ```
4. **Seed.** Run `supabase/seed.sql` in the Supabase SQL editor.
5. **RLS check.** Run `supabase/tests/rls_check.sql` in the SQL editor; it must report
   "Success. No rows returned".
6. **Secrets and functions:**
   ```
   supabase secrets set ANTHROPIC_API_KEY=... FDC_API_KEY=...
   supabase functions deploy food-search analyze-food analyze-menu analyze-text
   ```
7. **App config.** Put the project URL, anon key (Project Settings > API) and your signing team in the
   git-ignored `ios/Config.local.xcconfig`:
   `scripts/configure-ios.sh --supabase-url https://<ref>.supabase.co --anon-key <key> --team <TEAM_ID> --bundle-id <id>`.
8. **Generate the Xcode project** (Mac): `brew install xcodegen && cd ios && xcodegen`.
9. **Signing.** The signing team comes from `ios/Config.local.xcconfig` (step 7). Version 1 has no Meta glasses
   support; [GLASSES.md](GLASSES.md) has the separate test build.
10. **Run** on a physical iPhone (the camera and microphone need real hardware) with iOS 17.2 or later.
    The app is iPhone-only and portrait-only.

## Widgets and Siri

The widgets are a small second app inside the app. Both ids follow your bundle id, so there is nothing to choose:

| What | Id |
|---|---|
| Widgets | `<bundle id>.widget` |
| App Group, the folder they share with the app | `group.<bundle id>` |

Xcode's automatic signing normally registers both the first time you run `scripts/install-on-iphone.sh` or
`scripts/release-to-app-store.sh`. In App Store Connect you still create one app, for the bundle id only. If signing fails with an
error about an App Group or a profile, do this once at developer.apple.com/account > **Identifiers**:

1. Choose **App Groups** in the menu at the top right, then **+**, and add `group.<bundle id>`.
2. Choose **App IDs**. Open `<bundle id>`, tick **App Groups** > **Configure**, choose the group and save. HealthKit stays ticked.
3. Do the same for `<bundle id>.widget`. If it isn't there, add it with **+** > App IDs > App > Explicit.
4. Run the script again.

Without the group the app still works, but the widgets only say "Open NutraVision". The release script refuses such a build.

Siri needs no setup or extra permission in Apple's portal. The app saves today's totals for the widgets (`ios/NutraCore`,
`WidgetSnapshot`) and replaces them on sign-out; the widgets never use the network.

## Verify

```
npm test                                   # Node + PGlite; runs anywhere (schema, RLS, seed, Edge Functions)
cd ios/NutraCore && swift test             # Mac: core logic tests
cd ios && xcodegen generate && xcodebuild -project NutraVision.xcodeproj -scheme NutraVision -destination 'generic/platform=iOS' build
```

## Demo accounts

On a new project they use `demo1234` (from `supabase/seed.sql`). On the live project they use the demo password you set with `scripts\secure-backend.ps1`.

| Account | Role |
|---|---|
| doctor@nutravision.demo | Doctor |
| maria@nutravision.demo | Patient, Type 2 diabetes |
| james@nutravision.demo | Patient, hypertension, one pending recommendation |
| alex@nutravision.demo | Patient, bodybuilding |

## Demo walkthrough

1. Sign up as a patient with Type 2 diabetes + Hypertension and the goal "lose 0.5 kg/week"; the Dashboard shows computed daily targets.
2. Dashboard > Hands-free scan. Point the phone at a plate, say "scan this" and hear the name, calories and verdict (about 8 s). Say "add it"; it is logged to the right meal and you hear the new daily total.
3. Point it at a packaged item's barcode; the result is spoken without a command. Say "add it".
4. Tap the Add tab (＋), search "greek yogurt"; see USDA generic and branded results and add one with a serving size.
5. Open Diary (MyFitnessPal layout), then Progress: colored month calendar and 12-month year heatmap.
6. Log exercise (a run) from the Add tab, then More > Apple Health to import a workout; remaining calories on the Dashboard increase.
7. Sign in as doctor@nutravision.demo and send a link request to the patient. Patient: More > Care Team > accept. Doctor opens the patient's diary, then sends lower sodium targets. Patient accepts; targets and verdicts change (More > Conditions shows the active rules).
8. More > Diet Plans: start the Bodybuilding sample plan, swap a food, keep it as the active plan.

## Device checks to run once

The code was written without a compiler or device, so the first build and run will surface fix-ups.

- **(a) First Xcode build compiles.** Likeliest spots: Swift Charts `.value(String, ...)` calls in `NutrientTrendCard` and `WeightTrendChart`.
- **(b) Hands-free scan.**
  - "Scan this" gives a spoken result.
  - The app must not react to its own speech; if it does, tune `echoTail` in `VoiceLoop`.
  - Check phone calls and Siri interrupting a hands-free scan.
- **(c) Cameras.** Phone barcode scan starts (DataScanner), and photo capture in Hands-free scan never gets stuck.
- **(d) Apple Health.** Connect; a workout appears once with a heart; a food shows in Health > Nutrition and disappears when deleted in the app.
- **(e) Keep the phone unlocked** during a hands-free scan. The app keeps the screen awake; a locked phone pauses the camera.

## Known limitations

- No push notifications: pull to refresh or reopen the app.
- Without a connection, patients can log and change foods, drinks, weight and exercise; everything else needs one, and so does the whole doctor side.
- The phone must stay unlocked during a hands-free scan.
- Keyword-based gluten/FODMAP/pregnancy flags miss unnamed ingredients.
- AI portion estimates are estimates.
- Demo-grade security: anyone can sign up as a doctor; patients must accept links.
