# App Store submission kit

Everything App Store Connect asks for that isn't code. Fill in the `[brackets]`.

## Before you submit

Account and build:

- [ ] Apple Developer Program membership ($99/year), as an **organization**. Guideline 5.1.1(ix) says healthcare apps should be submitted by the legal entity that provides the service, not by an individual developer.
- [ ] Set your Team ID and a bundle ID you own (for example `com.[yourcompany].nutravision`) in the git-ignored `ios/Config.local.xcconfig`: `scripts/configure-ios.sh --team <TEAM_ID> --bundle-id <id>`.
- [ ] Build with Xcode 26 or later (the iOS 26 SDK). App Store Connect rejects older builds.

Server (commands are in `docs/BACKEND-SETUP.md`):

- [ ] Keep the Supabase project running. On the Free plan it pauses after about a week with little database activity, and then nobody can sign in. The **Keep Supabase awake** workflow prevents that once it's on `main` and the repo has the `SUPABASE_URL` and `SUPABASE_ANON_KEY` secrets. Check that it's green on the day you submit.
- [ ] Know the Free plan's limits: 500 MB of database, and **no automatic backups**, so lost data can't be recovered. The privacy policy therefore doesn't mention backups; if you start making them, say in "Retention and deletion" how long you keep them.
- [ ] Add the `ANTHROPIC_API_KEY` secret. Photo scans don't work without it.
- [ ] Redeploy `food-search` and `analyze-food`, and remove the old Gemini secrets. Until then the server can still send photos to Google, which the consent screen and privacy policy don't mention.
- [ ] Add custom SMTP and the password reset redirect URL. If your email provider isn't Supabase, add it to the service providers in the privacy policy.
- [ ] Change the demo accounts' password **now**, not on submission day. The current one is in this public repo, and the demo doctor counts as verified, so anyone could use it to send requests to real patients. Also check that no other doctor was verified automatically by migration `0004` (`select email from profiles where role = 'doctor' and verified_at is not null`). In the Supabase SQL editor:

  ```sql
  update auth.users
     set encrypted_password = extensions.crypt('<new password>', extensions.gen_salt('bf'))
   where email like '%@nutravision.demo';

  -- Sign out anyone who got in with the old password.
  delete from auth.sessions
   where user_id in (select id from auth.users where email like '%@nutravision.demo');
  ```

  Don't commit the new one. Put it only in App Store Connect's review information. For the UI tests, also save it as the `DEMO_PASSWORD` Actions secret in the GitHub repo; use only letters and digits. CI blanks it out of the logs it publishes.

Website (privacy policy and support page, in `site/`):

- [ ] Replace these two tokens everywhere in `site/` and `docs/app-store/privacy-policy.md`. The two versions of the policy must say the same thing.
  - `[EFFECTIVE_DATE]`: the day you publish.
  - `[CONFIRM_DATA_AGREEMENTS]`: delete it once the sentence before it is true. Accept Supabase's data processing agreement, and check that Anthropic's commercial terms cover your account.
- [ ] Turn off **Supabase > Authentication > Audit Logs > Write audit logs to the database**, and clear `auth.audit_log_entries`. It keeps names and emails of deleted accounts. Then drop the policy's "Sign-in records" sentences.
- [ ] Turn on GitHub Pages: repo **Settings > Pages > Source: GitHub Actions**.
- [ ] Merge to `main`. After that you can also run **Actions > Publish website** by hand. It stops with an error if a token is left.
- [ ] In the app, open More > Privacy & data and tap both links. They must load before you submit.

App Store Connect:

- [ ] Declare the regulated medical device status: your app > **App Compliance** > **Declare Regulated Medical Device**. Health & Fitness and Medical apps must answer in the EU, UK and US. "No" is right only if NutraVision isn't cleared, registered or self-certified as a medical device anywhere, and doesn't need to be. If you're not sure, ask a regulatory adviser: the app comments on blood pressure and blood sugar readings.
- [ ] Answer the age rating questions (below).
- [ ] Take screenshots at a size App Store Connect lists for iPhone, for example 6.3" (1206 × 2622) or 6.9" (1320 × 2868). The app is iPhone only, so no iPad screenshots. The CI screen tour images come from a 6.3" simulator and can be used if they are exactly that size.
- [ ] Run `supabase/demo_refresh.sql` on the day you submit, and check that the demo doctor is still verified.

## Listing

**Name:** NutraVision
**Subtitle (30):** Food log for health conditions
**Category:** Health & Fitness (secondary: Medical)
**Devices:** iPhone only
**Age rating:** answer the questionnaire as the app is, and let Apple work out the rating. It won't be 4+.

| Question | Answer | Why |
|---|---|---|
| Health or Wellness Topics | Yes | Calorie tracking and diet advice. Apple rates this 9+ or higher |
| Medical or Treatment Information | Frequent (suggested) | Guidance for each condition, and what to do about a dangerous blood pressure or blood sugar reading. Apple rates "Infrequent" 13+ and "Frequent" 16+ |
| Messaging and Chat | Yes (suggested) | Doctors can send a patient a written recommendation; patients can't reply |
| User-Generated Content | No | Nothing is shared publicly. Only doctors a patient accepts see their entries |
| Advertising, Unrestricted Web Access, Social Media | No | |

**Promotional text (170):**
Log food by photo, barcode or search, see whether each food fits your condition, and share your diary with your doctor.

**Description:**
NutraVision is a food diary built around health conditions. Tell it about type 2 diabetes, high blood pressure, kidney disease, IBS, celiac disease or any of 16 conditions and goals, and every food you log is checked against the limits for that condition.

- Log food by snapping a photo, scanning a barcode, searching the USDA database, or saying "scan this" in a hands-free scan.
- See calories, protein, carbs, fat, saturated fat, sodium and fiber against daily targets made for your body and conditions.
- Know why a food doesn't fit: too much sodium for DASH, too many carbs for diabetes, gluten for celiac.
- Log blood pressure, blood sugar and drinks against a fluid limit, with clear advice when a reading is in a dangerous range.
- Keep a symptom diary for IBS, IBD, celiac disease or EoE, and see which foods were often followed by symptoms. Each digestive condition comes with recipe ideas from the GI Nutrition Foundation.
- Track weight, workouts and your logging streak. Connect Apple Health to bring in workouts and steps.
- Share with your doctor. Accept a doctor's request and they can follow your diary, send new targets or a diet plan, and you choose whether to accept.
- For doctors: a patient list you can sort by who needs attention, with each patient's week at a glance and CSV export.

Condition guidance follows published guidelines from the NIH, the American Heart Association, the USDA and the FDA. Each condition lists its sources in the app.

NutraVision is not medical advice. Talk to your doctor before changing your diet.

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
> - Apple Health is optional: More › Apple Health. The app reads workouts, weight, steps and active energy, and writes the food and weight the user logs.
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
| User Content › Photos or Videos | Yes | Food photos, sent to Anthropic for analysis and not stored by us |
| Identifiers › User ID | Yes | The account ID stored with every entry |
| Sensitive Info | Yes | Pregnancy is one of the conditions, and Apple lists it here |
| User Content › Other User Content | Yes | Free-text notes, custom foods and doctors' notes |
| Other Data › Other Data Types | Yes | Birth date, sex, and doctors' specialty and license number |
| Usage Data › Other Usage Data | Yes | Daily count of AI scans, to apply a limit |
| Device ID, Diagnostics, Location, Financial | No | |

## Export compliance

`ITSAppUsesNonExemptEncryption` is `NO` in Info.plist (HTTPS only), so App Store Connect won't ask on each build.

## Likely review questions

- **1.4.1 (medical):** sources are cited in the app, and it doesn't diagnose or suggest medicine doses. It does say what to do when a blood pressure or blood sugar reading is dangerous, including when to call 911. If asked, explain that the doctor features are for licensed clinicians whose licenses are checked before they can add patients.
- **5.1.1(i) (privacy policy):** linked in App Store Connect and in the app, under More › Privacy & data and on the sign-up screen.
- **5.1.1(v) (account deletion):** More › Delete account removes the account and its data immediately. Server logs expire later, as the privacy policy says.
- **5.1.1(ix) (healthcare apps):** submit from an organization account, in the name of the legal entity that runs NutraVision.
- **5.1.2 (data shared with AI):** a consent screen before the first AI scan names Anthropic's Claude, and photos go to no other AI. The privacy screen and policy say the same.
- **5.1.3 (health data):** Apple Health data isn't used for advertising, sold, or sent to the AI. Doctors see it only after the patient accepts them.
- **2.1 (completeness):** the Supabase project is running, the Anthropic key has credit, the demo data is fresh, and the demo password in the review information works.
