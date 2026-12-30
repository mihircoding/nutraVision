# NutraVision Privacy Policy

_Effective [EFFECTIVE_DATE]_

NutraVision ("the app") is an iPhone food diary for people managing a health condition, with optional sharing to their doctor. This policy explains what the app collects, why, and the choices you have. Questions: nutravision7@gmail.com.

## What we collect

- **Account:** your name, email address, password (stored hashed by our sign-in provider, Supabase) and whether you're a patient or a doctor. Doctors also give a specialty and license number.
- **Your body and goals:** birth date, sex, height, weight, activity level, health conditions, goal weight and daily targets.
- **Your diary:** foods and servings, nutrition, custom foods, drinks and fluid limit, blood pressure, pulse and blood sugar readings, symptoms (with severity, stool type and notes), workouts, weigh-ins and diet plans.
- **Care team:** requests from doctors and your answers, the recommendations and plans they send, and the private notes they keep about your care.
- **Food photos:** only when you scan food with the camera. See "AI food recognition" below. We also count how many AI scans you make each day, to apply a daily limit.
- **Apple Health:** only if you connect it. See "Apple Health" below.
- **Technical records:** Supabase, which runs our servers, logs requests from the app. These logs can include your IP address, the approximate location it suggests, and the type of device or app making the request.

The app doesn't ask for your location, contacts or photo library, and doesn't use advertising identifiers. It has no ads, no tracking and no third-party analytics.

## How we use it

Only to run the app:

- to show your diary and your progress against your targets
- to calculate recommended targets from your birth date, sex, height, weight, activity level, goal and conditions
- to check foods against your conditions
- to share your data with doctors you've accepted
- to check doctors' license numbers
- to keep the service working and secure

We don't sell your data or use it for advertising.

## Who can see it

- **You.** Other patients can't see your data.
- **Doctors you accept.** A doctor whose license number we've checked can send you a request by entering your account's email address. Until you accept, they learn only that a patient account with that email exists and whether you've answered. After you accept, they can see your profile (including birth date and conditions), diary, readings, symptoms, workouts, weight and plans, including workouts and weight imported from Apple Health. They can also save the last 30 days of your food log as a file, which is then in their hands.
- **After you revoke access.** You can revoke a doctor's access at any time in Care Team, and they stop seeing your data immediately. They can still see that they were linked to you and the recommendations they sent. Their private notes about you are hidden from them while access is off.
- **Us.** We run the database, so we can access what's in it, for example to check a doctor's license number.
- **Service providers** that process data for us:
  - **Supabase** hosts the database, our server functions and sign-in.
  - **Anthropic** analyzes food photos.
  - **USDA FoodData Central** and **Open Food Facts** answer food searches and barcode lookups. Our server sends them only the search text or barcode, or the names of foods recognized in a photo. They never receive your account, your diary or your IP address.

If you're a doctor, patients you send a request to can see your name, email address, specialty and license number.

## AI food recognition

When you scan food with the camera, a reduced copy of the photo goes through our server to Claude, an AI model made by Anthropic, to identify the food and estimate portions. The copy carries no location or other camera details, and your name, diary and health details aren't sent with it. We don't store the photo.

Under Anthropic's commercial terms, it doesn't use these photos to train its models by default. Its published policy is to delete them within 30 days, unless they're flagged for breaking its usage policy or the law requires keeping them.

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

Apple Health data is never used for advertising, sold, or sent to Anthropic. You can turn access off in the Health app under Sharing.

## Reminders

Meal reminders are optional. They're scheduled on your iPhone, and we don't receive your reminder times.

## Retention and deletion

We keep your data while your account exists. You can delete entries in the app at any time.

**More › Delete account** permanently deletes your account and everything in it: profile, diary, readings, symptoms, workouts, weights, foods, plans, care team links, recommendations and doctors' notes about you. If you're a doctor, diet plans a patient has accepted from you stay with that patient, but are no longer linked to you.

Some things are outside your account, so deleting it doesn't remove them:

- **Backups** of the database are kept for [BACKUP_WINDOW], so deleted data can remain in them for that long.
- **Apple Health** keeps what the app wrote there. You can delete it in the Health app.
- **Your iPhone** keeps a few app settings until you delete the app.
- **Files a doctor saved** while they had access stay with that doctor.
- **Technical records** are kept until Supabase's logs expire.

## Security

Data is encrypted in transit (HTTPS). Database rules limit each patient's data to that patient and the doctors they've accepted.

## Children

NutraVision isn't directed to children under 13, and we don't knowingly collect their data.

## Not medical advice

NutraVision shows nutrition information against targets based on published guidelines. It doesn't diagnose or treat any condition. Talk to your doctor before changing your diet.

## Changes

If this policy changes, we'll post the new version here and update the date above.
