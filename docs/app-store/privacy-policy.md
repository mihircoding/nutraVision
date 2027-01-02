# NutraVision Privacy Policy

_Effective [EFFECTIVE_DATE]_

NutraVision ("the app") is an iPhone food diary for people managing a health condition, with optional sharing to their doctor. This policy explains what the app collects, why, and the choices you have. Questions: nutravision7@gmail.com.

## What we collect

- **Account:** your name, email address, password (stored hashed by our sign-in provider, Supabase) and whether you're a patient or a doctor. Doctors also give a specialty and license number.
- **Your body and goals:** birth date, sex, height, weight, activity level, health conditions, goal weight, daily targets, and goals by weekday or meal.
- **Your diary:** foods and servings, nutrition, custom foods, favorite foods, saved meals and recipes (for an imported recipe also its link and any ingredients that aren't counted), planned meals, drinks, fluid, potassium and phosphorus limits, blood pressure, pulse and blood sugar readings, symptoms (with severity, stool type and notes), workouts, weigh-ins, body measurements, fasts, water goal and drink sizes, and diet plans.
- **Care team:** requests from doctors and your answers, the recommendations and plans they send, and the private notes they keep about your care.
- **Who viewed your records:** when a doctor you've accepted sees you in their patient list, opens your records or saves a copy in the app, we record their name, what they did and when. You can see this in Care Team.
- **Two-step sign-in:** if a doctor turns it on, Supabase stores the key that checks their codes.
- **Food photos:** only when you scan food or a menu with the camera, or choose a photo to scan. See "AI food recognition" below. We also count how many AI scans you make each day, to apply a daily limit.
- **Community, if you join:** the display name you choose, your posts, replies and reactions, who you block, and reports you make. We also count recent actions to prevent spam.
- **Apple Health:** only if you connect it. See "Apple Health" below.
- **Technical records:** Supabase, which runs our servers, logs requests from the app. These logs can include your account ID, what the app requested, your IP address, the approximate location it suggests, and the type of device or app making the request.
- **Messages to us:** if you email us, we keep your message to answer it. Our website is hosted by GitHub, which logs visitors' IP addresses.

The app doesn't ask for your location, contacts or access to your photo library (if you choose a photo to scan, iOS gives the app only that one), and doesn't use advertising identifiers. It has no ads, no tracking and no third-party analytics.

## How we use it

Only to run the app:

- to show your diary and your progress against your targets
- to calculate recommended targets from your birth date, sex, height, weight, activity level, goal and conditions
- to check foods against your conditions
- to identify the food in your photos and descriptions
- to look for foods that were often followed by symptoms
- to point out readings and patterns to you and the doctors you've accepted
- to send account emails, such as password resets
- to share your data with doctors you've accepted
- to check doctors' license numbers
- to keep the service working and secure

We don't sell your data or use it for advertising.

## Who can see it

- **You.** Other patients can't see your data, except what you post in the community. Members who joined see your display name, posts and replies, never your name, email, conditions or diary. Doctors can't use the community with a doctor account. We read reported posts to moderate them.
- **Recipe sites you choose.** When you import a recipe from a link, your iPhone opens that page itself, without cookies. The site sees your IP address and that the NutraVision app asked for the page, as with any visit. We send it nothing from your account.
- **Doctors you accept.** Doctors can send requests only after we verify their account. They do it by entering your account's email address. Until you accept, they learn only that a patient account with that email exists, and whether and when you answered. Decline requests from doctors you don't know. After you accept, they can see your profile (including birth date and conditions), diary, readings, symptoms, workouts, weight, body measurements, custom foods and plans, including workouts, weight and readings imported from Apple Health, and which app or device a reading came from. They can also export the last 30 days of your food log, readings, symptoms and drinks as files, or as a one-page summary, which are then in their hands. They never see your fasts, water goal, favorites, saved meals and recipes, planned meals, or progress photos.
- **After you revoke access.** You can revoke a doctor's access at any time in Care Team, and they stop seeing your data immediately. They can still see your email address, that they were linked to you, and the recommendations they sent with your answers. They can send a new request, which you can decline. Their private notes about you are hidden from them while access is off.
- **Us.** We run the database, so we can access what's in it, for example to check a doctor's license number.
- **Service providers** that process data for us:
  - **Supabase** hosts the database, our server functions and sign-in.
  - **Anthropic** analyzes photos of food and menus, and meal descriptions you type.
  - **USDA FoodData Central** and **Open Food Facts** answer food searches and barcode lookups. Our server sends them only the search text or barcode, or the names of foods recognized in a photo or description, or the ingredients of a recipe you import. They never receive your account, your diary or your IP address.

If you're a doctor, patients you send a request to can see your name, email address, specialty and license number.

Supabase and Anthropic process your data under agreements that require them to protect it at least as well as this policy does. [CONFIRM_DATA_AGREEMENTS] The food databases receive nothing that identifies you.

## AI food recognition

When you scan food with the camera or choose a photo, a reduced copy of the photo goes through our server to Claude, an AI model made by Anthropic, to identify the food and estimate portions. The copy carries no location or other camera details, and your name, diary and health details aren't sent with it. We don't store the photo.

Menu scan works the same way: a reduced copy of your photo of a restaurant menu goes to Claude to read the dishes and estimate their nutrition. How each dish fits your conditions and daily targets is worked out on your iPhone, and isn't sent to Anthropic.

If you describe a meal in words, or add a note to a photo, that text takes the same route, without your name, diary or health details. Please leave those out of what you type. We don't store the text. Food names recognized in it are looked up in USDA FoodData Central.

Nutrition labels you scan are read on your iPhone. That photo isn't sent anywhere.

Under Anthropic's commercial terms, it doesn't use these photos and texts to train its models by default. Its published policy is to delete them within 30 days, unless they're flagged for breaking its usage policy, in which case it can keep them for up to 2 years, or the law requires longer.

The app asks for your consent before your first scan after you sign in. You can say no, or stop scanning at any time, and log food by search or barcode instead.

## Camera, microphone and speech

- **Camera:** used to scan food and barcodes. Barcodes are read on your iPhone.
- **Microphone and speech recognition:** used only while hands-free scanning is open, to hear commands such as "scan this". Apple's speech recognition turns your voice into text. This happens on your iPhone if it supports that for English. If it doesn't, the audio is sent to Apple to be recognized. We don't record or store the audio or the text.

You can turn these off in the iPhone's Settings.

## Apple Health

If you connect Apple Health:

- **We read and store** your workouts (type, time, duration, distance and calories) and weight, including past entries. If you delete one in Apple Health, we delete our copy the next time the app syncs.
- **We read but don't store** today's steps and active energy, which are shown on your dashboard.
- **We write** the food (name and nutrition) and weight you log.
- **Only if you turn on "Import readings"**, we also read and store your blood pressure, the pulse measured with it, and your blood sugar: the value, time, whether it was before or after a meal, the name of the app or device that saved it (which can include your name, as in "Maria's iPhone"), whether it was typed in, and Apple Health's ID for it. We go back one year. From a glucose sensor we keep the last reading of each hour, plus the lowest when it's low and the highest when it's very high. If you delete a reading in Apple Health, we delete our copy the next time the app syncs.
- **Only if you turn on "Save the readings I log"**, we write the blood pressure, pulse and blood sugar you log in the app. If you delete one in the app, we delete what we wrote.

Apple Health data is never used for advertising, sold, or sent to Anthropic. You can turn access off in the Health app under Sharing. That stops new imports and exports. You can also turn the import and saving of readings off in More › Apple Health. Workouts, weights and readings already imported stay in your account until you delete them, and deletions in Apple Health reach us only while it's connected.

## Reminders

Reminders for meals and readings are optional. They're scheduled on your iPhone, and we don't receive your reminder times.

## Withdrawing consent

- **AI food recognition:** turn off **Allow AI food recognition** in More › Privacy & data. Signing out also clears your consent, so the app asks again.
- **Apple Health:** turn access off in the Health app under Sharing.
- **A doctor's access:** revoke it in Care Team.
- **Everything:** delete your account in the app. If you can't sign in, email us and we'll delete it.

## Retention and deletion

We keep your data while your account exists. In the app you can delete food, workouts, saved foods and inactive plans, symptoms from the last 30 days, readings from the last 90 days, weigh-ins from the last year, and today's latest drink. To delete anything else, email us or delete your account.

Leaving the community or deleting your account deletes your posts, replies and reactions. Your blocks, and any ban, stay until you delete your account. If a post was reported, we keep a copy of its text until the report is closed and up to 6 months after, or until the author deletes their account. Reports you made stay without your account ID after you delete your account.

**More › Delete account** permanently deletes your account and everything in it: profile, diary, readings, symptoms, workouts, weights, body measurements, fasts, foods, favorites, saved meals and recipes, planned meals, diet plans, care team links, recommendations, doctors' notes about you and the record of who viewed you. If you're a doctor, your name stays in your patients' records of who viewed them, and diet plans a patient has accepted from you stay with that patient, but are no longer linked to you.

Some things are outside your account, so deleting it doesn't remove them:

- **Apple Health** keeps what the app wrote there. You can delete it in the Health app.
- **Progress photos** never leave your iPhone. We don't receive them, and they aren't in the phone's backups. Deleting your account on that iPhone deletes them. If you delete your account from another phone, they stay on the first one until you delete the app there.
- **Widgets** keep today's calories and a few nutrient totals on your iPhone. Lock Screen widgets show calories only. The app removes them when you sign out.
- **Offline copy:** so the app works without a connection, a patient's iPhone keeps their profile, recent diary, readings and symptoms, recent food searches and barcodes, and entries that haven't synced. The files are protected while the phone is locked with a passcode, aren't in backups, and are removed when you sign out. If you are signed out for another reason, for example because you signed out on another phone, entries that haven't synced stay for up to 30 days, so that they can sync when you sign in again; they are removed sooner if someone else signs in. Nothing about patients is kept on doctors' phones.
- **Import and export:** an import reads only the file you choose, on your iPhone, and saves its entries to your diary. Exported files contain health data; once you share them, we can't protect them.
- **Your iPhone** keeps a few app settings, including Apple Health sync markers labeled with your account ID, until you delete the app.
- **Files a doctor saved** while they had access stay with that doctor.
- **Technical records** are kept until Supabase's logs expire. Sign-in records, which can include your name and email address, may stay in our database after that. Email us to have yours removed.

## Security

Data is encrypted in transit (HTTPS). Database rules limit each patient's data to that patient and the doctors they've accepted. Doctors can protect their account with two-step sign-in.

## Children

NutraVision isn't for children under 13, and the app doesn't accept a birth date under that age. If you think a child has given us data, email us and we'll delete it. The community is for people aged 18 or over.

## Not medical advice

NutraVision shows nutrition information against targets based on published guidelines. It doesn't diagnose or treat any condition. Talk to your doctor before changing your diet or making medical decisions.

## Changes

If this policy changes, we'll post the new version here and update the date above.
