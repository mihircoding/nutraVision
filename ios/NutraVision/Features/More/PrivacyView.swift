import SwiftUI

/// A plain-language summary of what the app stores, where it goes and who can see it.
/// Keep it in step with PrivacyInfo.xcprivacy and the App Store privacy label.
struct PrivacyView: View {
    @AppStorage(AIConsent.key) private var aiConsent = false

    var body: some View {
        List {
            Section("What NutraVision stores") {
                item("person.crop.circle", "Your account",
                     "Name, email and whether you're a patient or a doctor. Doctors also give a specialty and license number, and can turn on two-step sign-in.")
                item("fork.knife", "Your profile and diary",
                     "Birth date, sex, height, activity level, goal weight, foods, favorites, saved meals and recipes, meal plans, servings, drinks, workouts, weigh-ins, body measurements, fasts, blood pressure and blood sugar readings, symptom diary, health conditions, targets and diet plans.")
                item("externaldrive", "Where it's kept",
                     "In NutraVision's database (hosted by Supabase), protected so other patients can't read your data.")
                item("iphone", "A copy on your iPhone",
                     "So the app works without a connection, your iPhone keeps your profile, recent diary, recent food searches and anything still waiting to sync. It is encrypted while your phone is locked with a passcode, isn't in backups, and is removed when you sign out. If you're signed out for another reason, only what hasn't synced stays, for up to 30 days or until someone else signs in, so it can still sync. Doctors' phones never keep patients' records.")
            }
            Section("Who can see it") {
                item("photo.on.rectangle", "Progress photos: only you",
                     "They stay on this iPhone, are never uploaded and aren't in its backups. They're lost if the phone is, and deleted with your account.")
                item("person.2", "Doctors you accept",
                     "A doctor sees your diary, progress, weight, body measurements, readings and symptoms only after you accept their request. They never see your fasts or progress photos. They can also keep private notes about your care. Care Team shows when a doctor looked, and lets you revoke access anytime.")
                item("bubble.left.and.bubble.right", "The community, if you join",
                     "Other patients who joined can read your posts and replies. They see the display name you choose, never your name, email, conditions or diary. Leaving the community deletes them.")
                item("eye.slash", "No ads or tracking",
                     "NutraVision has no ads, no tracking and no third-party analytics.")
            }
            Section("When data leaves the app") {
                item("sparkles", "Food photos and descriptions",
                     "Photo scans, and what you type to describe a meal or a photo, are sent to Claude, an AI model by Anthropic, to identify the food. NutraVision doesn't save them, and Anthropic normally deletes them within 30 days. Nutrition labels are read on your iPhone.")
                item("magnifyingglass", "Food search and barcodes",
                     "The words or barcode go through our server to USDA FoodData Central and Open Food Facts, without your name or account. If you import a recipe from a link, your iPhone opens that page itself: the site sees your IP address, as with any visit, and nothing from your account.")
                item("mic", "Voice commands",
                     "Only in hands-free scanning. Your iPhone turns speech into text if it can; otherwise Apple's servers do. NutraVision doesn't keep the audio.")
                item("heart", "Apple Health",
                     "Only if you connect it: workouts, weight, steps and active energy come in; food and weight go out. If you also turn it on, blood pressure, pulse and blood sugar come in, with the name of the app or device they came from, and readings you log go out. Doctors you accept can see what came in, except steps and active energy.")
                item("square.and.arrow.up", "Files you import or export",
                     "An import reads only the file you choose, on your iPhone, and adds its entries to your diary. An export makes files with your health data; whoever you share them with can read them.")
                item("square.grid.2x2", "Widgets",
                     "If you add a NutraVision widget, today's calories and a few nutrient totals are kept on your iPhone for it. Lock Screen widgets show calories only. They are removed when you sign out.")
            }
            Section("Your choices") {
                // Turning it on happens on the consent screen, which explains where photos and descriptions go.
                if aiConsent {
                    Toggle("Allow AI food recognition", isOn: $aiConsent).tint(Theme.accent)
                }
                item("trash", "Delete your account",
                     "More › Delete account permanently removes your account and its data. Server logs expire later; see the privacy policy.")
            }
            Section("More information") {
                webLink("Privacy policy", AppLinks.privacyPolicy)
                webLink("Support", AppLinks.support)
                // Open Food Facts' license (ODbL) asks apps that show its data to credit it.
                webLink("Food data: Open Food Facts (ODbL)", URL(string: "https://world.openfoodfacts.org")!)
            }
            Section {
                Text("NutraVision is not medical advice. Talk to your doctor before changing your diet or making medical decisions.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Privacy & data")
    }

    private func webLink(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack {
                Text(title).foregroundStyle(Color.primary)
                Spacer()
                Image(systemName: "arrow.up.right.square").foregroundStyle(Color.secondary).accessibilityHidden(true)
            }
        }
        .accessibilityHint("Opens in Safari")
    }

    private func item(_ symbol: String, _ title: String, _ detail: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.accent)
        }
        .accessibilityElement(children: .combine)
    }
}
