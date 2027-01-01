# Selling NutraVision to people and to clinics

They look like one product but the law treats them differently. This is a planning summary checked on 31 December 2026, not legal advice.

| | People | Clinics |
|---|---|---|
| Who chose the app | The patient | The clinic, for its patients |
| HIPAA (US) | Usually doesn't apply, even if the patient shares data with their doctor ([HHS](https://www.hhs.gov/sites/default/files/ocr-health-app-developer-scenarios-2-2016.pdf)) | Applies. You become the clinic's "business associate" and must sign an agreement (a BAA) ([HHS](https://www.hhs.gov/hipaa/for-professionals/privacy/guidance/business-associates/index.html)) |
| Hosting | Supabase Free to start; a paid plan before you charge, for backups | Supabase Team plan plus its HIPAA add-on |
| How they pay | Apple's in-app purchase, required for sales to individuals ([Apple 3.1.3(c)](https://developer.apple.com/app-store/review/guidelines/)) | You invoice the clinic. Confirm with Apple that patient accounts paid for by a clinic qualify: its rule names employees and students |

## Recommended order

1. **People first, free.** Finish the Mac tests, publish, and learn what people use.
2. **Show clinics a demo with made-up patients.** The demo accounts are enough, and no patient data means no HIPAA. Ask what they'd pay for.
3. **Then a paid plan for people**, for a diagnosed condition if you want FSA/HSA claims to be possible ([FSA-HSA.md](FSA-HSA.md)).
4. **Set up for clinics only once one wants to buy.** It costs a lot every month, so let a real customer trigger it.

## Before a clinic's real patients use it

- [ ] **A company** (such as an LLC), a healthcare lawyer, and cyber liability insurance.
- [ ] **A signed agreement with each clinic, and with everyone who handles the data for you:**
  - **Supabase:** Team plan or higher, reported at $599 a month before the HIPAA add-on and required backups. The add-on's price isn't
    published ([summary](https://axonbuild.com/blog/is-supabase-hipaa-compliant/)). Get a written quote.
  - **Anthropic** (photo scans): offers one for its API, with a HIPAA-ready setup and only certain features
    ([Anthropic](https://privacy.claude.com/en/articles/8114513-business-associate-agreements-baa-for-commercial-customers)). Otherwise turn
    photo scans off for clinics.
  - **Your email provider**, if emails mention a clinic or patient.
- [ ] **A separate database for clinics.** HHS says a consumer version can stay outside HIPAA if its data is kept separate.
- [ ] **A written security risk assessment**, staff rules, and a plan for a data breach.
- [ ] **A clinician** who checks and signs off every limit and warning in the app.

## The medical device question: ask before you charge anyone

The FDA updated its rules in January 2026. "General wellness" apps are exempt, but lawyers' summaries say an app falls outside that if it refers to
specific diseases or diagnostic thresholds, or prompts medical action
([summary](https://www.faegredrinker.com/en/insights/publications/2026/1/key-updates-in-fdas-2026-general-wellness-and-clinical-decision-support-software-guidance)).
**NutraVision does those things:** disease-specific limits, low blood sugar advice, blood pressure crisis advice and doctor flags. Other
exemptions may apply, so ask an FDA lawyer. The answer also decides what you tell Apple in its medical device declaration.

Health apps outside HIPAA can still have duties under the FTC's rules and state health privacy laws. Start with the
[FTC's checklist](https://www.ftc.gov/business-guidance/resources/mobile-health-apps-interactive-tool).

## What the app still needs

Clinics:

- Clinic accounts: several staff sharing patients, with an administrator who can remove someone who leaves.
- The record of who viewed a patient exists, and the patient sees it. Clinics will also want to search it themselves, keep it for years, and
  have it cover reads outside the app. Today it goes when the patient deletes their account; ask the lawyer how long you must keep it.
- Two-step sign-in exists for doctors, but each doctor chooses it. Clinics will want it required, and automatic sign-out.
- Export into the clinic's record system. The PDF summary and CSV work today; a direct connection comes later.

People:

- In-app purchase, a way to restore it, and subscription terms.
- A decision on what stays free. Keep the safety warnings free.

## The code is public

Anyone can read this repository. If you want to sell the app, decide whether to make it private: repo Settings > General > Change visibility.
First check what depends on it being public: on GitHub's free plan, private repositories get limited Mac build time and no Pages website, which
hosts the privacy and support pages Apple needs.
