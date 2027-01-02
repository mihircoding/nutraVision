import SwiftUI

struct MoreView: View {
    @Environment(AppModel.self) private var app
    @State private var error: String?
    @State private var careTeam = CareTeamModel()
    @State private var confirmingDelete = false
    @State private var deleting = false

    var body: some View {
        NavigationStack {
            List {
                if let profile = app.profile {
                    Section {
                        VStack(alignment: .leading) {
                            Text(profile.fullName).font(.headline)
                            Text(profile.email).font(.subheadline).foregroundStyle(.secondary)
                            if profile.role == .doctor {
                                Label(profile.isVerified ? "License verified" : "License verification pending",
                                      systemImage: profile.isVerified ? "checkmark.seal.fill" : "clock")
                                    .font(.footnote)
                                    .foregroundStyle(profile.isVerified ? Theme.good : Theme.moderation)
                                    .padding(.top, 2)
                            }
                        }
                    }
                    if profile.role == .patient {
                        Section {
                            NavigationLink("Profile & Goals") { ProfileGoalsView(profile: profile) }
                            NavigationLink {
                                CareTeamView()
                            } label: {
                                HStack {
                                    Text("Care Team")
                                    Spacer()
                                    if careTeam.pendingCount > 0 {
                                        Text("\(careTeam.pendingCount)").font(.caption.bold()).foregroundStyle(.white)
                                            .padding(.horizontal, 7).padding(.vertical, 2)
                                            .background(Theme.bad, in: Capsule())
                                            .accessibilityLabel("\(careTeam.pendingCount) pending")
                                    }
                                }
                            }
                            NavigationLink("Community") { CommunityView() }
                        }
                        Section("Food") {
                            NavigationLink("Meal planner") { MealPlannerView() }
                            NavigationLink("My meals & recipes") { SavedMealsView() }
                            NavigationLink("Recipes") { RecipesView() }
                            NavigationLink("Diet Plans") { DietPlansView() }
                            NavigationLink("Conditions") { ConditionLibraryView() }
                        }
                        Section("Health") {
                            NavigationLink("Weight history") { WeightHistoryView() }
                            NavigationLink("Weight plan") { WeightPlanView(userId: profile.id, subject: nil) }
                            NavigationLink("Check my calorie target") { CalorieCheckView() }
                            NavigationLink("Body measurements") { MeasurementsView(userId: profile.id, subject: nil) }
                            NavigationLink("Water & fluids") { WaterView() }
                            if profile.offers(.fasting) { NavigationLink("Fasting timer") { FastingView() } }
                            NavigationLink("Vitals") { VitalsView() }
                            NavigationLink("Symptoms") { SymptomsView() }
                            NavigationLink("Visit summary") { VisitSummaryView(patient: profile) }
                        }
                        Section("Your data") {
                            NavigationLink("Import history") { ImportView() }
                            NavigationLink("Export my data") { ExportDataView() }
                            NavigationLink("Sync") { SyncStatusView() }
                        }
                        Section("Settings") {
                            NavigationLink("Reminders") { RemindersView() }
                            NavigationLink("Apple Health") { AppleHealthView() }
                            #if canImport(MWDATCore)
                            NavigationLink("Glasses") { GlassesSettingsView() }
                            #endif
                        }
                    }
                }
                if app.profile?.role == .doctor {
                    Section {
                        NavigationLink("Two-step sign-in") { SecondStepSettingsView() }
                    } footer: {
                        Text("Protects your patients' records if someone learns your password.")
                    }
                }
                Section {
                    if app.profile?.role == .patient { NavigationLink("How to use the app") { HowToView() } }
                    NavigationLink("Privacy & data") { PrivacyView() }
                }
                Section {
                    SignOutButton { error = $0 }
                    if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
                }
                Section {
                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        HStack {
                            Text("Delete account")
                            if deleting { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(deleting)
                } footer: {
                    Text("Permanently deletes your account and everything in it: your diary, readings, symptoms, workouts, weights, body measurements, fasts, water settings, foods, favorites, saved meals, recipes, meal plans, diet plans, recommendations, care team links and community posts. Progress photos on this iPhone are deleted too.")
                }
                .confirmationDialog("Delete your account?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Delete account and all data", role: .destructive) { deleteAccount() }
                } message: {
                    Text("This can't be undone.")
                }
                Section {
                    Text("NutraVision is not medical advice. Talk to your doctor before changing your diet or making medical decisions.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Version \(Self.version)").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("More")
            .onAppear { Task { await careTeam.load() } }  // reload when returning from Care Team
        }
    }

    /// "1.0 (1)": marketing version and build number, both set in project.yml.
    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    private func deleteAccount() {
        deleting = true
        error = nil
        Task {
            do {
                try await Backend.shared.deleteAccount()  // the auth listener then shows the welcome screen
            } catch {
                self.error = error.localizedDescription
            }
            deleting = false
        }
    }
}
