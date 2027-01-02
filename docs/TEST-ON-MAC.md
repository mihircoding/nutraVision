# Test NutraVision on a Mac and iPhone

Up to an hour for the automated tests (you don't have to watch), then 45 minutes by hand on the phone. The automated
tests cover sign-up, search, the diary, weight, and the patient and doctor screens in a simulator. The list below covers what they
can't: the camera, voice, Apple Health, notifications, and the real server.

## Let Claude do it on this Mac

Open the Claude desktop app on the Mac, start a Claude Code session in the folder from [Get the code](#get-the-code), and paste this:

```text
Read docs/TEST-ON-MAC.md. Run scripts/test-on-mac.sh. If a test fails, find the cause, fix it and run it again until
everything passes; don't skip or weaken a test. Then install the app on my connected iPhone with
scripts/install-on-iphone.sh and run scripts/check-release.sh. Ask me before you change anything on the live server.
At the end, give me a short summary: what passed, what you fixed, and what I still have to do by hand.
```

You still sign in to Xcode, unlock the phone and do the [Must test](#must-test) list yourself. To do all of it yourself, go on below.

## Get the code

You need Xcode 26 or later (App Store, a large download: start it first; open it once when it's done) and [Homebrew](https://brew.sh).

```bash
brew install node xcodegen
```

```bash
git clone -b nutravision-device-146rp2 https://github.com/mihircoding/nutraVision.git ~/Desktop/NutraVision-test
```

Already have that folder? Get the latest version instead: `cd ~/Desktop/NutraVision-test && git pull`

## Run the automated tests

```bash
~/Desktop/NutraVision-test/scripts/test-on-mac.sh
```

It runs every automated test, prints a summary and says where it saved it. **Paste that summary to Claude.** The screenshots are in the same
folder, under `build/mac-tests`. If a tool is missing, it tells you what to install.

It uses a made-up server on the Mac, never the real one. It makes its own simulators and deletes them afterwards, so yours stay as they are.
Quit the Simulator app first, and leave the Mac alone while the app tests run. Ctrl-C stops it and cleans up.

In a hurry? Add `--quick` to leave out the simulator. That takes a few minutes.

## Install on the iPhone

1. In Xcode > Settings > Accounts, sign in with your Apple ID.

2. Settings. **If this Mac has built NutraVision before,** copy them over:

   ```bash
   cp ~/Desktop/NutraVision/ios/Config.local.xcconfig ~/Desktop/NutraVision-test/ios/
   ```

   **If not,** fill in the two values in `<...>`. The Team ID is at developer.apple.com > Membership. The key is in
   Supabase > Project Settings > API Keys: use the **publishable** or **anon** key, never the secret one.

   ```bash
   ~/Desktop/NutraVision-test/scripts/configure-ios.sh --team <TEAM_ID> --bundle-id com.mihircoding.nutravision --supabase-url https://fhuqvjediuhpjzflskgo.supabase.co --anon-key <KEY>
   ```

3. Connect the iPhone (iOS 17.2 or later) with a **data** cable, unlock it and tap **Trust**. Turn on
   **Settings > Privacy & Security > Developer Mode** and restart the phone.

4. Install (3 to 5 minutes the first time):

   ```bash
   ~/Desktop/NutraVision-test/scripts/install-on-iphone.sh
   ```

   If it stops with a message, look it up under Troubleshooting in [INSTALL-ON-IPHONE.md](INSTALL-ON-IPHONE.md).

**No iPhone, or signing won't work?** Do step 2, then run the line below, pick any iPhone simulator at the top of Xcode and press ⌘R.
You can do tests 1 and 5 to 10 there (for 5, the simulator has its own Health app; for 10, turn off the Mac's Wi-Fi). For 2, type the
number printed under the barcode. For 3, drag a food photo from the Mac onto the simulator, then choose it with **Choose a photo**.
Only 4, the hands-free scan, needs a real iPhone.

```bash
cd ~/Desktop/NutraVision-test/ios && xcodegen generate && open NutraVision.xcodeproj
```

## Must test

Have ready: the demo password you chose, a packaged food with a barcode, and a plate of food. Do [Update the real server](#update-the-real-server) first.

Tick each one. If one fails, write down its number and what you saw, and take a screenshot.

- [ ] **1. Sign in.** `maria@nutravision.demo` with your new password. *Expect:* the Dashboard with today's calories, not an
  error. This proves the app reaches the real server.
- [ ] **2. Barcode.** + > **Barcode** > allow the camera > scan a package. *Expect:* the right product. Add it, and it
  appears in the Diary once. Try a soda can too. Then open Barcode again and type the number instead: same product.
  Then + > **Search food** > "quaker oatmeal". *Expect:* no result above 900 kcal per 100 g.
- [ ] **3. Photo scan.** + > **Photo scan** > photograph a plate. *Expect:* first an explanation that the photo goes to
  Claude, then the foods with grams and calories. Then photograph a keyboard: it should find no food.
  Last, tap the photo button at the top right and choose a food photo you took earlier: it should work the same way.
- [ ] **4. Hands-free scan.** Dashboard > **Hands-free scan** > allow everything.
  - Say "scan this". *Expect:* it speaks the food and whether it fits.
  - Stay quiet while it talks. *Expect:* it doesn't react to its own voice.
  - Say "add it". *Expect:* the food is in the Diary, once.
  - Scan again and say "don't add it". *Expect:* "Skipped", and nothing new in the Diary.
  - Say "stop scanning". *Expect:* the screen closes and the orange microphone dot goes away.
- [ ] **5. Apple Health.** More > **Apple Health** > Connect > Turn On All. Log a food, then look in the Health app under
  Nutrition. Delete the food in NutraVision. *Expect:* it leaves Health too. Then add a workout by hand in Health and reopen NutraVision.
  *Expect:* it shows under Exercise once, even after you reopen the app again.
- [ ] **6. Reminders.** More > **Reminders** > turn one on for 2 minutes from now, allow notifications, lock the phone.
  *Expect:* it arrives.
- [ ] **7. A new patient.** Sign out and create a patient with an email you own. *Expect:* it asks for a birth date, height and
  weight, then shows targets. Keep this account for tests 8 and 9.
- [ ] **8. Doctor and patient together.** Sign in as `doctor@nutravision.demo` > **Requests** > send one to the new patient.
  Sign in as that patient > More > **Care Team** > Accept. Back as the doctor, open the patient: their name and birth date show at the
  top of every tab. Send a recommendation, then accept it as the patient. *Expect:* the Dashboard targets change.
- [ ] **9. Delete the account.** As the new patient: More > **Delete account**. *Expect:* you're back at the welcome screen,
  signing in again fails, and the doctor no longer lists them.
  Before deleting, you can also tap **Revoke** in Care Team while the doctor's phone shows the patient. *Expect:* "No longer shared with you".
- [ ] **10. Bad connection.** As the doctor, turn on Airplane Mode and open a patient. *Expect:* "Loading…", "Not loaded"
  or an error with Retry. It must **never** say "No readings" or "0 kcal" while offline. Turn it off and tap Retry: the data appears.

## If you have time

- [ ] **11. Interruptions.** During a hands-free scan, trigger Siri, switch to another app and back, or put in AirPods. *Expect:* "scan this" still works afterwards.
- [ ] **12. Say no.** Turn off NutraVision's camera in the iPhone's Settings, then open Barcode, Photo scan and Hands-free scan. *Expect:*
  a clear message each time, not a black screen.
- [ ] **13. Large text and dark mode.** Settings > Display & Brightness. *Expect:* everything stays readable.
- [ ] **14. Dangerous reading.** More > **Vitals** > log blood pressure 185/112. *Expect:* emergency advice before it saves. Delete it afterwards.
- [ ] **15. Widgets.** Open NutraVision once, then hold the Home Screen > Edit > Add Widget > NutraVision. Add the small and the medium one, and
  one on the Lock Screen. *Expect:* the same calories as the Dashboard. Log a food: they follow within a few seconds. Tap **Barcode** on
  the medium one: the scanner opens and nothing is logged. Sign out: every widget says to sign in. If a widget only ever says "Open
  NutraVision", the App Group is missing: see [SETUP.md](SETUP.md#widgets-and-siri).
  Leave one overnight. *Expect:* in the morning it shows today's goal and "Open to update", never yesterday's number.
- [ ] **16. Siri.** "Hey Siri, log water in NutraVision", "how many calories do I have left in NutraVision", "scan a menu with NutraVision".
  *Expect:* the drink is in the Dashboard once, the number matches, and the camera opens. Ask for the calories with the phone locked:
  Siri must ask you to unlock it first.
- [ ] **17. Everything else** is in [MANUAL-TESTS.md](MANUAL-TESTS.md).

## Update the real server

Do this **before the must-test list** if you haven't since 31 December: several tests depend on it. It changes the live project.

1. Go to the new folder and sign in to Supabase (it opens the browser). Only use this folder: older code brings the wrong calories back.

   ```bash
   cd ~/Desktop/NutraVision-test && npx supabase login
   ```

2. Move the demo patients' history up to today, or their diaries open empty:

   ```bash
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/demo_refresh.sql
   ```

3. Update the food search and photo scan on the server. **Don't skip this:** without it some products show four times their real
   calories, missing sodium isn't pointed out, and short barcodes such as those on soda cans aren't found:

   ```bash
   npx supabase functions deploy food-search analyze-food analyze-menu analyze-text --remote=fhuqvjediuhpjzflskgo --use-api --yes
   ```

   Then add the new database rule: a verified doctor who changes their name, specialty or license number has to be checked again.
   It changes no existing account, and running it twice does no harm:

   ```bash
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/migrations/0009_recheck_renamed_doctors.sql
   ```

   And the columns for potassium and phosphorus. It only adds empty columns, and running it twice does no harm. Without it the app works,
   but doesn't save or show either one's limit:

   ```bash
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/migrations/0010_potassium_phosphorus.sql
   ```

   And two-step sign-in for doctors, with the record of who viewed a patient. Without it the app works, but a code isn't required by the
   database and views aren't recorded:

   ```bash
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/migrations/0011_clinic_security.sql
   ```

   And the newest features: the community, favorites and saved meals, the meal planner, fasting, water goals and body measurements, and goals by weekday or meal.
   Until each has run, the app says that feature isn't available yet. Reports in the community need a daily look: [COMMUNITY.md](COMMUNITY.md).

   ```bash
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/migrations/0012_community.sql
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/migrations/0013_saved_meals.sql
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/migrations/0014_meal_planner.sql
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/migrations/0015_fasting_water_measurements.sql
   npx supabase db query --remote=fhuqvjediuhpjzflskgo --yes -f supabase/migrations/0016_goal_settings.sql
   ```

## Meta glasses (optional)

This installs a separate test build with glasses support. It replaces NutraVision on the phone and keeps its data.
What you need and what to test: [GLASSES.md](GLASSES.md).

```bash
~/Desktop/NutraVision-test/scripts/install-on-iphone.sh --glasses
```

Run it without `--glasses` to go back.

## Tell Claude

Send the failed numbers with what you saw, for example: "4: it said the calories, then scanned again by itself". If
the app closes by itself, also send the crash report: iPhone Settings > Privacy & Security > Analytics & Improvements >
Analytics Data > the newest file that starts with **NutraVision**.
