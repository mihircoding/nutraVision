# Manual tests: the error-prone parts

Automated tests cover the logic. These cover what only a real phone, camera or second person
can check. Each test says **why** it might break, so you know what to look for.

**Setup:** the app installed on your iPhone ([INSTALL-ON-IPHONE.md](INSTALL-ON-IPHONE.md)). The backend is your
live Supabase project, already set up. The demo accounts use the demo password you set with `scripts\secure-backend.ps1`.

**Short on time?** Do [TEST-ON-MAC.md](TEST-ON-MAC.md) first: it has the Mac setup and the 10 tests that matter most.

> **Heads up:** these run against your **live** project. Test accounts you create stay there. Delete them in the
> app (More > Delete account), which test I1 covers anyway.

Tick each box when it passes. If one fails, note the test ID, what you saw, and a screenshot. That's enough for
Claude to fix it.

Priority: **P1** = likely to break or would lose data · **P2** = annoying · **P3** = edge case.

---

## A. Sign-up, sign-in, onboarding

- [ ] **A1 (P1) New patient end to end.** Create account > Patient > a new email > password `test1234` >
  Create account. Choose a birth date, enter height and weight, and finish all 3 steps (pick Type 2 diabetes + Hypertension, goal −0.5 kg/week).
  **Expect:** the Dashboard shows calorie and macro targets, not zeros. *Why:* the profile row is created by a
  database trigger. If email confirmation wasn't turned off (BACKEND-SETUP step 2), this stalls.
- [ ] **A2 (P1) Wrong password.** Sign in as `maria@nutravision.demo` with `wrong`. **Expect:** a readable error,
  and the app stays usable.
- [ ] **A3 (P2) Duplicate email.** Sign up again with Maria's email. **Expect:** an error such as "User already
  registered", not a frozen spinner.
- [ ] **A4 (P2) Escape from onboarding.** Create another account, and on step 1 tap **Sign out** (top left).
  **Expect:** back to Welcome. *(Was missing. Fixed.)*
- [ ] **A5 (P1) Doctor sign-up keeps credentials.** Sign up as Doctor with a specialty and license number.
  Then check that the doctor's profile shows them. *Why:* the credentials are saved in a second step after the
  account exists.
- [ ] **A6 (P2) Sign out, then sign in as someone else.** Maria → sign out → James. **Expect:** no trace of
  Maria's diary, and no leftover red error banner. *(Banner fix.)*
- [ ] **A7 (P2) Airplane mode at launch.** Turn on Airplane mode, force-quit, open the app. **Expect:** as a patient, the Dashboard
  with what was saved on the iPhone and a line that says "No connection". As a doctor, an error with Retry and Sign out, not an
  endless spinner. Turn Airplane mode off and tap Retry.

## B. Logging food

- [ ] **B1 (P1) Search.** + > Search food > "greek yogurt". **Expect:** USDA results (generic and branded)
  within ~3 s. Add one with 2 servings. It appears in the right meal, and the Dashboard total goes up.
- [ ] **B2 (P1) Barcode, first time ever.** On a fresh install, + > Barcode. **Expect:** iOS asks for camera
  permission right away. Allow it, then scan any packaged food. *(Before the fix it never asked, and barcode
  scanning was stuck.)*
- [ ] **B3 (P2) Barcode with camera denied.** Settings > NutraVision > Camera off, then + > Barcode.
  **Expect:** a message and an **Open Settings** button that goes to the right place.
- [ ] **B3b (P2) Barcode by number.** + > Barcode, type the digits printed under a barcode > **Look up**. **Expect:** the
  same product as scanning it. The button stays off until there are 8, 12, 13 or 14 digits.
- [ ] **B4 (P1) Photo scan.** + > Photo, photograph a real plate. **Expect:** separate items (for example
  rice, chicken, salad) with grams and calories in about 5–10 s. Change one item's grams and the calories update.
  Tap Add.
- [ ] **B5 (P2) Photo of something that isn't food** (a keyboard). **Expect:** "No food found" (or
  similar), and nothing gets logged.
- [ ] **B5b (P2) A photo taken earlier.** + > Photo scan > the photo button at the top right > pick a food photo.
  **Expect:** the same result as with the camera, and iOS doesn't ask for access to your photos.
- [ ] **B6 (P1) Decimal comma.** iPhone Settings > General > Language & Region > Region = Germany. In Create
  Food enter fat `2,5` and protein `12,5`, save it, then log it. **Expect:** 2.5 g and 12.5 g, not 0.
  Repeat with grams `12,5` in Food Detail. Set the region back afterwards. *(Fixed: both used to become 0.)*
- [ ] **B7 (P3) Silly numbers.** In Create Food, type kcal `99999999999999999999`. **Expect:** Save stays
  disabled with a "Check the numbers" hint, and the app doesn't crash. *(Used to crash the app every time that
  food was shown.)*
- [ ] **B8 (P1) Log to a past day.** Diary > Previous day > Add Food on Dinner > add something. **Expect:** it
  appears on that day, not today. The "Fits / Not recommended" verdict should reflect *that* day's total.
  *(Verdict fix.)*
- [ ] **B9 (P2) Double-tap Add.** Tap Add twice quickly. **Expect:** one entry, not two.
- [ ] **B10 (P2) Edit and delete.** Tap a diary entry, change servings 1 → 3, and Save. The totals triple.
  Swipe left and Delete. It's gone, and the totals drop.

## C. Exercise, weight, progress

- [ ] **C1 (P1) Exercise adds to the goal.** Log a 30-minute run. **Expect:** the Dashboard's remaining calories
  go up by the run's kcal (if "add exercise calories" is on in Profile).
- [ ] **C2 (P1) Delete exercise.** In the Diary, swipe left on the run > Delete. **Expect:** it's gone and
  remaining calories drop back. *(This was impossible before.)*
- [ ] **C3 (P2) Back-dated weight.** Log today's weight, then log a lower weight dated last week. **Expect:**
  Profile still shows *today's* weight. *(Fixed.)*
- [ ] **C4 (P2) Progress updates live.** Open the Progress tab, tap +, log food, close the sheet. **Expect:**
  today's calendar color updates without switching tabs. *(Fixed.)*
- [ ] **C5 (P3) Month and year edges.** On Progress, go back across a month boundary and to the Year view.
  Tap a day and the Diary for that day opens.

## D. Apple Health (real phone only)

- [ ] **D1 (P1) Connect.** More > Apple Health > Connect > **Turn On All** > Allow.
- [ ] **D2 (P1) Food goes to Health.** Log a food. **Expect:** in the Health app > Browse > Nutrition >
  Energy Consumed, the entry appears with NutraVision as the source.
- [ ] **D3 (P1) Edit and delete reach Health.** Edit that entry to 3 servings: Health shows the new amount, not
  both. Delete it: it leaves Health. *(Editing used to leave Health unchanged.)*
- [ ] **D4 (P2) Partial permission.** In Health > your profile > Apps > NutraVision, turn off **Sugar** only,
  then log a food. **Expect:** the other nutrients still reach Health. *(Before the fix, one denied type
  silently blocked the whole entry.)*
- [ ] **D5 (P1) Workout import.** Record a short workout on an Apple Watch, or add one in Health > Browse >
  Activity > Workouts > Add Data. Reopen NutraVision. **Expect:** it appears in today's Exercise with a heart,
  once (not twice after reopening).
- [ ] **D6 (P2) Workout deleted in Health.** Delete that workout in Health, then reopen NutraVision.
  **Expect:** it disappears from the Diary. *(Was never removed before.)*
- [ ] **D7 (P1) Connect from the dashboard.** With a new account, tap **Connect Apple Health** on the Dashboard > Connect.
  **Expect:** "Connected", and the card is gone. With another new account, tap the card's ✕: it stays hidden, and More > Apple Health
  still works.
- [ ] **D8 (P1) Read only.** In Health > your picture > Apps > NutraVision, turn off everything under "Allow to write". **Expect:** workouts
  still arrive, and More > Apple Health says saving is off. *(Nothing was imported before.)*

## E. Doctor and patient (two accounts, ideally two phones)

- [ ] **E1 (P1) Link request.** As a **new** doctor account: send a request to a new patient's email. As the
  patient: More > Care Team > Accept. **Expect:** the doctor now sees the patient in Patients.
- [ ] **E2 (P1) Doctor reads the diary.** The doctor opens the patient's diary and progress. It's read-only:
  no Add, no swipe-delete.
- [ ] **E3 (P1) Recommendation changes targets.** Sign in as `james@nutravision.demo` > More > Care Team > open
  the pending recommendation > Accept. **Expect:** the sodium target becomes 1,400 mg, and salty foods' verdicts
  get stricter.
- [ ] **E4 (P2) Decline and revoke.** Decline a recommendation, then revoke the care link from either side.
  **Expect:** the doctor loses access to the diary immediately (pull to refresh).
- [ ] **E4b (P2) Revoke with a recommendation still pending.** Doctor sends a recommendation, patient revokes
  the doctor *without* answering it. **Expect:** it shows as Declined and can't be accepted any more.
- [ ] **E4c (P3) Double-tap Accept** on a care request. **Expect:** no red "Request not found".
- [ ] **E4d (P3) Doctor's sent list.** On a patient's **Plan** tab, send a recommendation. **Expect:**
  it appears in "Recommendations sent" right after the sheet closes.
- [ ] **E5 (P2) Request to an unknown email.** **Expect:** "No patient with that email".
- [ ] **E6 (P3) No live updates.** There are no push notifications. The other side's change shows after pull
  to refresh or reopening the app. That's expected, not a bug.

## F. Diet plans and conditions

- [ ] **F1 (P2)** More > Diet Plans > start the Bodybuilding sample > swap a food > keep it as active.
  **Expect:** only one plan is marked active.
- [ ] **F1b (P1) First condition becomes primary.** As a new patient, More > Conditions > Chronic kidney
  disease > Add to my conditions. **Expect:** Profile shows it as **Primary**, "No condition" is no longer
  ticked, and protein drops to about 12% of calories. *(It used to stay behind "No condition", which gave a
  kidney patient a normal-diet protein target.)*
- [ ] **F1c (P2) Start a plan twice.** Conditions > any condition > tap **Start this plan**. The button
  disables. Diet Plans shows it **once**.
- [ ] **F1d (P1) A doctor's plan sets targets.** Doctor sends a diet plan with lower calories; patient accepts.
  **Expect:** Dashboard targets change to the plan's. *(Accepting used to only file the plan away.)*
- [ ] **F2 (P2)** More > Conditions: the active rules match your conditions, and the verdict on a high-sodium
  food mentions blood pressure for a hypertension profile.

## G. Hands-free scan (phone camera and voice)

The tests that need Meta glasses, and the test build for them, are in [GLASSES.md](GLASSES.md); version 1 has no glasses support.

- [ ] **G1 (P1) Straight to the camera.** Dashboard > **Hands-free scan**, then + > **Hands-free scan**. **Expect:**
  no glasses/phone menu and no mention of glasses. The first time, it explains the AI, then iOS asks for Speech
  Recognition, Microphone and Camera; then the live picture appears.
- [ ] **G2 (P1) "Scan this".** Point the phone at a plate and say "scan this". **Expect:** within about 8 s you hear
  the food's name, calories and a verdict.
- [ ] **G3 (P1) "Add it".** Say "add it". **Expect:** it's logged to the meal for the current time, and you
  hear the new daily total.
- [ ] **G3b (P1) "Don't add it".** Scan again and say "don't add it". **Expect:** "Skipped", and nothing is logged.
- [ ] **G4 (P1) It doesn't hear itself.** While it's speaking, stay silent. **Expect:** it doesn't react to
  its own voice (for example by re-triggering "scan").
- [ ] **G5 (P2) Barcode with no command.** Point at a packaged item's barcode. **Expect:** the result is spoken
  without saying anything.
- [ ] **G6 (P2) Stop by voice.** Say "stop scanning". **Expect:** the screen closes. "Exit" works too.
- [ ] **G7 (P2) Interruptions.** During a hands-free scan, trigger Siri, or have someone call you. **Expect:**
  it pauses or ends cleanly, then works again when you reopen it.
- [ ] **G8 (P2) Camera denied.** Settings > NutraVision > Camera off, then open Hands-free scan. **Expect:** "Camera
  access is off", not a black screen that never explains itself.
- [ ] **G9 (P2) Leave mid-scan.** Say "scan this" and immediately leave the screen. **Expect:**
  no crash, and the mic indicator (orange dot) turns off.
- [ ] **G10 (P3) Locked phone.** Lock the phone during a hands-free scan. Known limitation: the camera pauses. It
  should resume or report clearly when unlocked.

## H. Time and resilience

- [ ] **H1 (P2) Past midnight.** Leave the app open on the Dashboard across midnight (or set the clock to
  23:58 via Settings > General > Date & Time and wait). Log a food after 00:00. **Expect:** the Dashboard
  shows a fresh day with only that food. *(It used to keep adding to yesterday's view.)*
- [ ] **H2 (P2) Time zone.** As Maria, check that the seeded meals show sensible times. The demo data is
  stored in UTC, so outside the Americas and Europe some meals land on the neighboring day. That's a known
  demo-data quirk, not an app bug.
- [ ] **H3 (P2) Kill and relaunch.** Force-quit mid-way through adding food. Relaunch. **Expect:** still signed
  in. Anything that was saved is shown once, and nothing appears twice.
- [ ] **H4 (P3) Dark mode and large text.** Settings > Display > Dark, and Text Size at the largest. Walk
  through Dashboard, Diary and Add. Nothing is unreadable or cut off so badly you can't use it.
- [ ] **H5 (P3) Rotation.** Turn the phone sideways with rotation lock off. **Expect:** the app stays upright.

---

## I. Newer features on this branch

- [ ] **I1 (P1) Delete account.** Create a throwaway patient, log a food, then More > Delete account > confirm.
  **Expect:** back at Welcome, and signing in with it fails. Nothing of it remains for a linked doctor.
- [ ] **I2 (P1) New doctor waits for verification.** Sign up as a Doctor and try to request a patient.
  **Expect:** "Your account is waiting for license verification". After
  `supabase/admin/verify_doctor.sql`, requests work.
- [ ] **I3 (P2) Forgot password.** Sign in > Forgot password? with **your own** email. Do the 2-minute dashboard
  fix in BACKEND-SETUP first. **Expect:** the email arrives, the link opens NutraVision, and it asks for a
  new password. *(Without the fix the link opens a dead localhost page.)*
- [ ] **I4 (P1) Vitals.** More > Vitals > Log a reading > Blood pressure **185/112**. **Expect:** crisis advice
  appears, and the value saves after you confirm. Glucose in mmol/L with a comma (`5,6`) is accepted.
- [ ] **I5 (P2) Fluids.** On the Dashboard's **Water & fluids** card tap +250 ml a few times. If a fluid limit applies (kidney
  disease), it warns when you go over.
- [ ] **I6 (P1) Symptom diary.** As `alex@nutravision.demo`: More > Symptoms shows past entries and the "foods
  often followed by symptoms" insight (yogurt). Log one with **Food stuck in throat or chest**: emergency
  advice shows.
- [ ] **I7 (P2) Quick add.** + > Quick add, 350 kcal, no name. It logs to the chosen meal. A 20-digit number is
  rejected. *(Bounded here today too.)*
- [ ] **I8 (P2) Doctor tools.** As the doctor, open Maria: **Export 30 days of food (CSV)** shares a file that
  opens in Numbers. **Notes** saves a clinical note that the patient can't see.
- [ ] **I9 (P2) AI scan quota.** Photo-scan many times in one day. **Expect:** after the daily limit, a clear
  "limit reached" message, not a generic failure.
- [ ] **I10 (P3) Recipes and new conditions.** Conditions > IBD or EoE: recipe ideas and medical sources show.

## Automated checks (run on the Mac)

```bash
cd ~/Desktop/NutraVision/ios/NutraCore && swift test
```

```bash
cd ~/Desktop/NutraVision && PATH=~/.local/node-v24.22.3-darwin-arm64/bin:$PATH npm test
```

## Added 31 December (after the five-part review)

Say the phrases in G with a scan result on screen.

- [ ] **N1 (P1) Refusing by voice.** Say "I won't add that". **Expect:** "Skipped." and nothing in the Diary. Then "cancel the scan":
  no new photo is taken. *(Fixed: both used to do the opposite.)*
- [ ] **N2 (P1) Naming the meal.** Say "add it to dinner, not lunch". **Expect:** it lands in Dinner. *(Fixed.)*
- [ ] **N3 (P2) Amounts by voice.** Say "add half of it". **Expect:** it asks you to set the amount on the phone; nothing is logged yet.
- [ ] **N4 (P1) Glucose in the wrong unit.** Vitals > + > Blood sugar, choose mmol/L and type 45. **Expect:** it asks if your meter shows
  mg/dL. Tap Change: the advice is now for a *low* reading. Cancel. *(Fixed: it gave the advice for a very high one.)*
- [ ] **N5 (P1) Drink saved after a dropped connection.** With a fluid limit set, turn on Airplane Mode and tap +250 ml.
  **Expect:** it counts at once, and a line at the top says it is waiting to sync. Turn Airplane Mode off: the line goes away and the 250 ml is there once.
- [ ] **N6 (P1) Doctor's plan edits.** As a doctor: Send recommendation > Diet plan, change the sodium, tap Cancel. **Expect:** it asks before
  discarding. Tap Done instead: the row says it includes your changes. *(Fixed.)*
- [ ] **N7 (P2) Targets that look like a slip.** As a doctor, send 150 kcal. **Expect:** it asks first. Go back.
- [ ] **N8 (P2) Editing by grams.** Tap a logged food whose serving has a weight. **Expect:** an Amount field in grams next to the stepper.
- [ ] **N9 (P2) A form left open.** Open More > Profile & Goals, then log a new weight with +. Go back to More. **Expect:** the form shows
  the new weight. *(Fixed: saving used to bring the old one back.)*
- [ ] **N10 (P2) Reminders after signing out.** Turn one on, sign out, sign in as someone else. **Expect:** it is off. *(Fixed.)*
- [ ] **N11 (P2) Weight deleted in Health.** Delete the newest weigh-in in Apple Health and reopen the app. **Expect:** the profile weight
  goes back to the one before it. *(Fixed.)*
- [ ] **N12 (P2) Export readings.** Vitals > ... > **Export 30 days (CSV)**, and as a doctor in a patient's ... menu. **Expect:** a file with
  blood pressure, blood sugar, symptoms and drinks, one row each, that opens in Numbers or Excel.
- [ ] **N13 (P2) Visit summary.** More > **Visit summary**, and as a doctor in a patient's ... menu. **Expect:** the last 30 days on one
  page. Share it to Files and open it: the PDF says the same, in black on white even in dark mode.
- [ ] **N14 (P3) Drinks in ml.** Scan a soda. **Expect:** the amount says ml, not g. Needs the updated food search.
- [ ] **N15 (P1) Taking food back by voice.** With a scan on screen, say "remove it from the log". **Expect:** "Skipped.", nothing logged.
  Scan again and say "add it and scan this". **Expect:** the first food is in the Diary and a second photo is taken.
  Scan again and say "I'm not sure". **Expect:** the scan stays on screen.
- [ ] **N16 (P1) One target changed after the doctor's.** Change only sodium in Profile & Goals without saving, accept a doctor's targets from
  the Dashboard, go back and save. **Expect:** your sodium, and the doctor's other targets. *(Fixed.)*
- [ ] **N17 (P2) Access ends while the chart is open.** As the patient, revoke the doctor who has your chart open; as the doctor, pull to
  refresh. **Expect:** "no longer shares", never "nothing logged". *(Fixed.)*
- [ ] **N18 (P2) Reading reminders.** More > **Reminders** > Readings: turn on Blood sugar two minutes from now and lock the phone.
  **Expect:** "Time for a reading", without naming blood sugar.
- [ ] **N19 (P3) Carbs per meal.** As Maria (diabetes), open the Diary. **Expect:** each meal shows its carbs next to its calories.
  Quick add 600 kcal with no carbs. **Expect:** that meal says "carbs incomplete".
- [ ] **N20 (P1) Check again after a low.** Vitals > + > Blood sugar, type 62 mg/dL, tap **Remind me in 15 minutes**, lock the phone.
  **Expect:** the reminder comes after 15 minutes. Do it again, then log 100: no reminder comes.
- [ ] **N21 (P1) Sudden weight gain.** As a patient with heart disease, CKD or liver disease, log a weight for yesterday, then one 3 kg (7 lb)
  higher for today, once from the + tab. **Expect:** a warning to call your doctor, the same text on the Dashboard and at the top of Weight, and an urgent flag in the doctor's list.
  Log yesterday's weight again for today: the flag goes away.
- [ ] **N22 (P2) Fast weight loss.** As a patient, log 80 kg for 20 days ago and 75 kg for today. **Expect:** the doctor's list shows
  "Weight down 5.0 kg (6%) in 20 days", and so does the visit summary under "To discuss".
- [ ] **N23 (P1) Potassium with kidney disease.** Add Chronic kidney disease in Conditions, then search "banana". **Expect:** "Higher in
  potassium: keep the portion small". Open Hypertension: a red line says not to add potassium-rich foods without asking.
- [ ] **N24 (P1) Counting potassium.** After migration 0010 and the function deploy: More > Profile & Goals, set Potassium limit 2000. Log a
  banana from search. **Expect:** the Dashboard has a Potassium card with its milligrams. Quick add 200 kcal: the card says "1 food doesn't list it".
- [ ] **N25 (P1) An unknown amount is never 0.** With kidney disease on, open a packaged food whose label has no potassium. **Expect:** "No potassium
  listed for this food". Its entry in the exported CSV has an empty potassium cell.
- [ ] **N26 (P1) Two-step sign-in.** After migration 0011: as a doctor, More > Two-step sign-in > Turn on, then Add to Passwords. Enter the code.
  Sign out and in again. **Expect:** it asks for the code before any patient shows, and a wrong code is explained. Turn it off again at the end.
- [ ] **N27 (P1) Who viewed my records.** As the demo doctor, open Maria and her visit summary. As Maria, More > Care Team > Who viewed my
  records. **Expect:** both views, with the doctor's name and the right times.
- [ ] **N28 (P1) Blood pressure in pregnancy.** With **Pregnancy** among the conditions, log 165/112. **Expect:** it says this is an emergency
  and to call now. 145/92 says to call today. Without Pregnancy, 165/112 is "High (stage 2)". Delete them afterwards.

## Added 2 January (offline diary, planner, fasting, import and more)

The short versions are tests 15 to 24 in [TEST-ON-MAC.md](TEST-ON-MAC.md). These go further. They need migrations 0012 to 0016.

**Offline**

- [ ] **O1 (P1) Edit and delete offline.** In Airplane Mode, log a food, change its servings, and delete an older one. Turn Airplane Mode off. **Expect:** the
  Diary shows the changed food once, and the deleted one doesn't come back. *Why:* three changes are sent in order.
- [ ] **O2 (P1) The connection drops halfway.** Log five foods quickly while you turn Airplane Mode on and off. **Expect:** five foods, none twice.
- [ ] **O3 (P1) Signing out with changes waiting.** In Airplane Mode log a food, then More > **Sign out**. **Expect:** it warns that the food would be lost. Cancel
  keeps it. After signing out anyway and signing in as someone else, nothing of the first person shows.
- [ ] **O4 (P2) Nothing wrong while offline.** In Airplane Mode open More > **Sync** and tap **Try now**. **Expect:** it says there is no connection.

**Adding food**

- [ ] **S1 (P1) A wrong label reading.** Scan a label at an angle, then compare every number. **Expect:** a number it isn't sure of is blank or pointed out.
  Change one and save: My Foods has your number.
- [ ] **S2 (P2) Label with a comma.** With the region set to Germany, scan a European label ("2,5 g"). **Expect:** 2.5 g, not 25 g.
- [ ] **S3 (P2) Say no to the camera.** On a fresh install, open **Scan a nutrition label** and tap Don't Allow. **Expect:** a message with **Open Settings** and a
  way to choose a photo, not a black screen. The same under Progress photos > Take a photo. *(Fixed.)*
- [ ] **S4 (P2) Copy and move.** Diary > **Diary options** > **Select foods** > choose two > **Move** to yesterday's dinner. **Expect:** they leave today and both
  days' totals are right. With Apple Health connected, the entries move there too.
- [ ] **S5 (P2) Your own recipe.** My meals & recipes > **New recipe** with 4 servings. Log one. **Expect:** a quarter of the total.

**Goals, planner, body**

- [ ] **T1 (P1) Weekday goals and your doctor.** Set more on weekends, then accept calories from your doctor. **Expect:** every day has the doctor's number,
  and Goals by weekday says why it can't be changed.
- [ ] **T2 (P1) Foods to avoid.** In Plan my week avoid **Peanuts** and turn on **Vegan**. **Expect:** no recipe with peanuts, and the note that recipes must still
  be checked. It never says a food is safe for an allergy.
- [ ] **T3 (P2) I ate this.** Meal planner > **I ate this**. **Expect:** it's in the Diary once, and the plan says "In your diary".
- [ ] **T4 (P1) Who isn't offered fasting.** Add **Type 1 diabetes**, **Pregnancy**, or a weight far too low for the height. **Expect:** no Fasting timer, or the reason
  why not. With **Type 2 diabetes** it asks you to speak to your doctor first.
- [ ] **T5 (P2) Water goal and fluid limit.** More > **Water & fluids** > set a goal. Then set a fluid limit in Profile & Goals. **Expect:** the limit replaces the goal,
  and nothing invites you to drink more.
- [ ] **T6 (P2) Measurements and the doctor.** Log a waist. **Expect:** the linked doctor sees it under Body > **Body measurements**, and never sees fasts or photos.

**Import and export**

- [ ] **X1 (P1) Dates.** Import a file with dates like 03/04. **Expect:** it asks whether the month or the day comes first, and the preview follows your answer.
- [ ] **X2 (P1) The same file twice.** Import it again. **Expect:** the preview lists the entries under "Already in your diary" and adds no second copy.
- [ ] **X3 (P2) Weights.** Import a weight file. **Expect:** it asks kg or lb if the file doesn't say, and the profile weight is the newest one.
- [ ] **X4 (P2) Export without a connection.** **Expect:** an error, never files with parts missing.
