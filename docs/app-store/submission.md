# App Store submission kit

Everything App Store Connect asks for that isn't code. Fill in the `[brackets]`.

## Before you submit

`scripts/check-release.sh` (on a Mac) checks every item marked ⚙ and says what to fix.

**1. Apple account** (start here: Apple has to approve it)

- [ ] Join the Apple Developer Program ($99/year) as an **organization**, which needs a registered company and its D-U-N-S number. Guideline 5.1.1(ix) says apps in healthcare, or that need sensitive information, should come from the legal entity that provides the service, not an individual.
- [ ] In App Store Connect > **Business**, accept the agreements and answer the EU trader question (Digital Services Act). Apple asks it even if you don't sell in the EU.

**2. Server**

- [ ] ⚙ Redeploy the functions and run migrations 0009 to 0019: steps 2 and 3 of "Before you leave" in [TEST-ON-MAC.md](../TEST-ON-MAC.md). The script can't see 0009.
- [ ] Authentication > **URL Configuration**: add `nutravision://auth/reset`. Authentication > **Emails > SMTP Settings**: add your own email provider, or password reset emails won't reach the public reliably. Name the provider in the privacy policy, in both copies.
- [ ] Authentication > **Multi-Factor**: turn on TOTP, which doctors' two-step sign-in uses.
- [ ] Set your own `FDC_API_KEY` (food search) and check that the Anthropic account has credit (photo scans).
- [ ] Keep the Supabase project awake. The Free plan pauses after about a week of little use, and has **no backups**. The **Keep Supabase awake** workflow prevents the pause once it's on `main`.
- [ ] Check that only doctors you checked are verified: `select email from profiles where role = 'doctor' and verified_at is not null`.

**3. Privacy policy and website**

- [ ] ⚙ In both `site/privacy.html` and `docs/app-store/privacy-policy.md`, which must say the same:
  - `[CONFIRM_DATA_AGREEMENTS]`: accept Supabase's data processing agreement and check that Anthropic's commercial terms cover your account. Then delete the token.
  - `[EFFECTIVE_DATE]`: the day you publish.
- [ ] Turn off **Supabase > Authentication > Audit Logs > Write audit logs to the database** and clear `auth.audit_log_entries`. It keeps names and emails of deleted accounts. Then drop the policy's "Sign-in records" sentences.
- [ ] ⚙ Repo **Settings > Pages > Source: GitHub Actions**, then merge to `main`. Apple rejects links that don't load.

**TestFlight first** (needs step 1, the server steps, and the first two items of step 4)

Your own team can test before the website and policy are finished, and without Apple's review.

- [ ] `scripts/release-to-app-store.sh --testflight`. Apple won't let this build reach the App Store or outside testers.
- [ ] App Store Connect > your app > **TestFlight > Internal Testing > +**: make a group and add people. They must be users of your App Store Connect team (up to 100).
- [ ] They install Apple's **TestFlight** app, accept the invitation and install NutraVision. A build works for 90 days.
- [ ] Testers outside your team (up to 10,000) need Apple's beta review and a privacy policy link, so finish step 3 first and use `--upload`.
- [ ] Use made-up health data: testers reach the real server. The Meta glasses version isn't part of this; install it by cable ([GLASSES.md](../GLASSES.md)).

**4. Build**

- [ ] ⚙ Register the bundle ID and create the app in App Store Connect (**Apps > + > New App**). The bundle ID can't change after the first upload. The widgets use a second ID, `<bundle id>.widget`, and the App Group `group.<bundle id>`; Xcode registers both. Create only one app, for the bundle ID.
- [ ] ⚙ On a Mac with Xcode 26 or later: `scripts/configure-ios.sh --team <TEAM_ID> --bundle-id <id>`.
- [ ] `scripts/release-to-app-store.sh` builds, checks and saves the app. Add `--upload` to send it.
- [ ] Install that build on an iPhone through TestFlight and run the tests in [TEST-ON-MAC.md](../TEST-ON-MAC.md). Apple asks for testing on a device.

**5. App Store Connect**

- [ ] Fill in the listing, privacy answers and review information below, plus price (free), copyright (`2027 <company>`) and content rights (yes, it shows third-party content: USDA and Open Food Facts).
- [ ] **Availability:** suggested United States only for version 1. The emergency advice says 911, and the app is in English.
- [ ] **App Compliance > Declare Regulated Medical Device.** Required for this category in the EU, UK and US. "No" is right only if NutraVision isn't cleared, registered or self-certified as a medical device anywhere, and doesn't need to be. Ask a regulatory adviser if you're not sure: the app comments on blood pressure, blood sugar and sudden weight gain.
- [ ] Answer the age rating questions (below).
- [ ] Upload screenshots: 1 to 10 at 1206 × 2622 (6.3") or 1320 × 2868 (6.9"), without transparency. Show the app in use, not the sign-in screen. To make a JPEG, which has none: `sips -s format jpeg in.png --out out.jpg`.

**6. On the day you submit**

- [ ] Run `supabase/demo_refresh.sql`, then sign in with both demo accounts. The demo doctor must be verified, with two-step sign-in **off**: a reviewer can't get the code.
- [ ] Run `scripts/check-release.sh` once more, then **Add for Review**.

## Listing

**Name:** NutraVision
**Subtitle (30):** Food log for health conditions
**Category:** Health & Fitness (secondary: Medical)
**Devices:** iPhone only
**Age rating:** answer the questionnaire as the app is, and let Apple work out the rating. It won't be 4+.

| Question | Answer | Why |
|---|---|---|
| Health or Wellness Topics | Yes | Calorie tracking and diet advice. Apple rates this 9+ or higher |
| Medical or Treatment Information | Frequent (suggested) | Guidance for each condition, and what to do about a dangerous blood pressure or blood sugar reading, or a sudden weight gain. Apple rates "Infrequent" 13+ and "Frequent" 16+ |
| Messaging and Chat | Yes (suggested) | Doctors can send a patient a written recommendation; patients can't reply |
| User-Generated Content | Yes | Patients aged 18 or over can post in the community |
| Social Media | Check | Read Apple's description next to the question; the community may fit it. Pick the 18+ rating yourself if Apple offers a lower one |
| Advertising, Unrestricted Web Access | No | |

**Promotional text (170):**
Log food by photo, barcode or search, see whether each food fits your condition, and share your diary with your doctor.

**Description:**
NutraVision is a food diary built around health conditions. Tell it about type 2 diabetes, high blood pressure, kidney disease, IBS, celiac disease or any of 16 conditions and goals, and every food you log is checked against the limits for that condition.

- Log food by snapping a photo, describing a meal, scanning a barcode or nutrition label, searching the USDA database, or saying "scan this" in a hands-free scan. Save your usual meals and your own recipes.
- Plan a week of meals with recipes that fit your conditions, and take the grocery list with you.
- Log without a connection; it syncs later. See your day in a widget.
- See calories, protein, carbs, fat, saturated fat, sodium and fiber against daily targets made for your body and conditions.
- Know why a food doesn't fit: too much sodium for DASH, too many carbs for diabetes, gluten for celiac.
- Log blood pressure, blood sugar and drinks against a fluid limit, with clear advice when a reading is in a dangerous range, and a reminder to check again.
- Set daily reminders for meals and readings.
- With kidney disease, count potassium and phosphorus against the limits your care team gave you.
- With heart, kidney or liver disease, get a warning when your weight goes up fast enough to be fluid.
- Bring the last 30 days to an appointment: one page to show or share as a PDF.
- Keep a symptom diary for IBS, IBD, celiac disease or EoE, and see which foods were often followed by symptoms. Each digestive condition comes with recipe ideas from the GI Nutrition Foundation.
- Track weight, workouts and your logging streak. Connect Apple Health to bring in workouts and steps.
- Share with your doctor. Accept a doctor's request and they can follow your diary, send new targets or a diet plan, and you choose whether to accept. See which doctors looked at your records, and when.
- For doctors: a patient list you can sort by who needs attention, with each patient's week at a glance, flags for dangerous readings and fast weight changes, and CSV export. Two-step sign-in is available.

Condition guidance follows published guidelines from the NIH, the American Heart Association, the USDA and the FDA. Each condition lists its sources in the app.

NutraVision is not medical advice. Talk to your doctor before changing your diet or making medical decisions.

Food data: USDA FoodData Central and Open Food Facts.

**Keywords (100):** diabetes,DASH,sodium,kidney,celiac,calorie counter,food diary,macros,barcode,dietitian,doctor

**Support URL:** https://mihircoding.github.io/nutraVision/support.html
**Privacy Policy URL:** https://mihircoding.github.io/nutraVision/privacy.html

## App Review information

**Sign-in required:** yes. Give two demo accounts:

| Role | Email | Password |
|---|---|---|
| Patient | maria@nutravision.demo | [the new demo password; don't write it here] |
| Doctor | doctor@nutravision.demo | [same] |

Before each submission, run `supabase/demo_refresh.sql` so the demo diaries reach the current date.

**Notes for the reviewer:**

> NutraVision is a food diary for people managing a health condition, with optional sharing to their doctor.
>
> - Patient account (Maria): Dashboard, Diary, the + button (search "banana", or Quick add), and More › Conditions. Each condition lists its medical sources.
> - Doctor account: Patients, then tap a patient. Doctors can see a patient only after the patient accepts a request. New doctor accounts start unverified, and can't add patients until we check their license number.
> - AI photo scan: the app explains, before the first scan, that the photo goes to Anthropic's Claude to identify the food. Photos aren't stored on our server.
> - Hands-free scan (Dashboard, or the + button) uses the phone's camera and microphone. Say "scan this", then "add it" or "skip". The on-screen buttons do the same if you don't allow the microphone. The app listens only while that screen is open, and doesn't keep audio.
> - Apple Health is optional: More › Apple Health. The app reads workouts, weight, steps and active energy, and writes the food and weight the user logs. Two separate switches on the same screen, off by default, import blood pressure, pulse and blood sugar, and save the readings the user logs.
> - An account is needed because the diary is stored in it and can be shared with a doctor.
> - Two-step sign-in (More, doctors only) is optional and off in the demo account.
> - Describe a meal (+ button) sends the typed text to Claude after the same consent. Nutrition labels are read on the phone.
> - Fasting timer (More, if it suits the profile): at most 16 hours, and not offered in pregnancy, under 18, when underweight or with type 1 diabetes.
> - Progress photos (More › Body measurements) stay on the phone.
> - AI menu scan (+ button > Menu scan): a photo of a restaurant menu goes to Claude in the same way. Which dishes fit is worked out on the phone.
> - The community is in More › Community and needs a patient account whose birth date is 18 or over. Members agree to guidelines that don't tolerate objectionable content or abusive users before they can read or post. Posts are filtered on the server. Every post and reply has a "..." menu to report it or block its author; three reports hide it automatically. We review reports within 24 hours, remove the content and ban the author. Contact: nutravision7@gmail.com, shown in the app under Community settings.
> - Privacy policy and support: More › Privacy & data. It's also linked from sign-up.
> - Account deletion: More › Delete account.
> - The app does not diagnose or treat anything. It shows nutrition against targets and says "not medical advice" at sign-up, in More and on every condition screen.

## App Privacy ("nutrition label") answers

Match `ios/NutraVision/PrivacyInfo.xcprivacy`. Tracking: **No** for everything. Every type below is **linked to the user** and used for **App Functionality** only.

| Data type | Collected | Notes |
|---|---|---|
| Contact Info › Name | Yes | Account name |
| Contact Info › Email Address | Yes | Sign-in |
| Health & Fitness › Health | Yes | Conditions, diary, readings, symptoms, weight |
| Health & Fitness › Fitness | Yes | Workouts |
| User Content › Photos or Videos | Yes | Photos of food and menus, sent to Anthropic for analysis and not stored by us |
| Identifiers › User ID | Yes | The account ID stored with every entry |
| Sensitive Info | Yes | Pregnancy is one of the conditions, and Apple lists it here |
| User Content › Other User Content | Yes | Free-text notes, custom foods, doctors' notes and community posts |
| Other Data › Other Data Types | Yes | Birth date, sex, and doctors' specialty and license number |
| Usage Data › Other Usage Data | Yes | Daily count of AI scans, to apply a limit, and which patients a doctor viewed and when |
| Device ID, Diagnostics, Location, Financial | No | |

## Export compliance

`ITSAppUsesNonExemptEncryption` is `NO` in Info.plist (HTTPS only), so App Store Connect won't ask on each build.

## Likely review questions

- **1.2 (user content):** before you submit, write two or three friendly posts from another account, so the reviewer finds something to report and block. Check reports daily: [COMMUNITY.md](../COMMUNITY.md).
- **1.4.1 (medical):** sources are cited in the app, and it doesn't diagnose or suggest medicine doses. It does say what to do when a blood pressure or blood sugar reading is dangerous, or weight goes up suddenly, including when to call 911. If asked, explain that the doctor features are for licensed clinicians whose licenses are checked before they can add patients.
- **5.1.1(i) (privacy policy):** linked in App Store Connect and in the app, under More › Privacy & data and on the sign-up screen.
- **5.1.1(v) (account deletion):** More › Delete account removes the account and its data immediately. Server logs expire later, as the privacy policy says.
- **5.1.1(ix) (healthcare apps):** submit from an organization account, in the name of the legal entity that runs NutraVision.
- **5.1.2 (data shared with AI):** a consent screen before the first AI scan names Anthropic's Claude, and photos and typed meals go to no other AI. The privacy screen and policy say the same.
- **5.1.3 (health data):** Apple Health data isn't used for advertising, sold, or sent to the AI. Doctors see it only after the patient accepts them.
- **2.1 (completeness):** the Supabase project is running, the Anthropic key has credit, the demo data is fresh, and the demo password in the review information works.
