# What only you can do

Written 2026-12-30. Each item needs your password, your money, your phone or your decision, so Claude stopped there and worked on other things. The full publishing checklist is [app-store/submission.md](app-store/submission.md).

## First, about 15 minutes

1. **Set a new demo password.** The old one was public in this repo, so the four demo accounts are now locked with a random password that nobody knows. Apple's reviewers need to sign in, so choose a new one and keep it somewhere safe:

   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\secure-backend.ps1
   ```

   The same script removes the unused Gemini key from Supabase and saves two GitHub secrets that item 2 needs.

2. **Merge [the pull request](https://github.com/mihircoding/nutraVision/pull/1) into `main`.** Supabase's Free plan pauses a project after about a week of little use, and then nobody can sign in. The check that prevents this only runs from `main`.

3. **Check your Anthropic credit** at console.anthropic.com. Photo scans stop working when it runs out.

4. **Get a free USDA key** at api.data.gov/signup, then run `npx supabase secrets set FDC_API_KEY=<key>`. Until then, food search uses a shared demo key that allows few searches an hour, so it will fail once several people use the app.

## Before you publish

5. **Privacy policy.** Accept Supabase's data processing agreement and check that Anthropic's commercial terms cover your account. Then remove `[CONFIRM_DATA_AGREEMENTS]` and fill in `[EFFECTIVE_DATE]`.
6. **Turn on the website:** repo Settings > Pages > Source: GitHub Actions. Apple requires the privacy and support links to load.
7. **Supabase settings:** turn off *Write audit logs to the database* (it keeps the emails of deleted accounts), add an email provider (custom SMTP), and add `nutravision://auth/reset` to the redirect URLs. Password reset doesn't work without that last one.
8. **Apple:** an organization developer account ($99 a year), the App Store listing, the age rating and the medical device question.
9. **Try it on a real iPhone:** camera, microphone, barcode and Apple Health don't work in a simulator. The steps are in [MANUAL-TESTS.md](MANUAL-TESTS.md).
10. **Upload the app from a Mac** with Xcode 26 or later.

## Decide

- **Hospitals.** To handle patient data for a US hospital you need signed HIPAA agreements. Supabase offers one only as a paid add-on on its Team and Enterprise plans, so the free setup is fine for people tracking their own food but not for a hospital. Ask a lawyer before a hospital uses it.
- **Backups.** The Free plan has none. If the database is lost, so is everyone's diary.
