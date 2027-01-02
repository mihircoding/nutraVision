import NutraCore
import SwiftUI

/// "Check my calorie target": what the body seems to use, and a small change to take over or ignore. Nothing changes by
/// itself. Who isn't offered this, and why: see `CalorieCheck`.
struct CalorieCheckView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault
    @State private var check: CalorieCheck?
    @State private var loadError: String?
    @State private var saving = false
    @State private var saveError: String?
    /// The target just taken over.
    @State private var accepted: Double?
    @State private var ignored = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let loadError {
                    InlineError(message: loadError) { Task { await load() } }
                }
                if let check {
                    content(check)
                } else {
                    EmptyNote("", loaded: false, failed: loadError != nil).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding()
        }
        .toolTitle("Calorie check", subject: nil)
        .task(id: reloadKey) { await load() }
        .refreshable { await load() }
    }

    private var reloadKey: String { "\(app.weightsVersion)|\(app.logsVersion)|\(app.profile?.targets.kcal ?? 0)|\(app.profile?.targetsSource.rawValue ?? "")" }

    @ViewBuilder private func content(_ check: CalorieCheck) -> some View {
        switch check.outcome {
        case .notOffered(let reasons): notOffered(reasons)
        case .notEnough(let missing): notEnough(missing)
        case .estimate(let energy, _):
            estimate(energy)
            target(check)
            footnotes
        }
    }

    // MARK: No estimate

    private func notOffered(_ reasons: [CalorieCheck.Reason]) -> some View {
        ReportCard(title: "Not offered right now") {
            Text("This check works out a calorie target from your food and weight. For you, that isn't the right guide at the moment.")
                .font(.subheadline)
            ForEach(Array(reasons.enumerated()), id: \.offset) { _, reason in
                CareNote(text: reason.text { unit.format(kg: $0) })
            }
        }
    }

    private func notEnough(_ missing: [CalorieCheck.Missing]) -> some View {
        ReportCard(title: "No estimate yet") {
            Text("A guess from too little would do more harm than good. Here is what's in the way:").font(.subheadline)
            ForEach(Array(missing.enumerated()), id: \.offset) { _, item in
                Label(item.text, systemImage: "info.circle").font(.subheadline)
            }
            Text("There's no rush, and no need to log perfectly. Your target stays as it is.").font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Estimate

    private func estimate(_ energy: WeightPlanAnalysis.Energy) -> some View {
        ReportCard(title: "What your body seems to use") {
            Text("About \(kcal(energy.usedKcal, to: 50)) a day").font(.title2.weight(.semibold))
            Text("Most likely between \(kcal(energy.usedKcal - energy.marginKcal, to: 50)) and \(kcal(energy.usedKcal + energy.marginKcal, to: 50)). This is an estimate, not a measurement.")
                .font(.subheadline)
            Text(basis(energy)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func basis(_ energy: WeightPlanAnalysis.Energy) -> String {
        "From \(counted(energy.loggedDays, "logged day")) and your weight trend over the last 4 weeks."
            + (energy.leftOutDays == 0 ? "" : " \(counted(energy.leftOutDays, "day")) that \(energy.leftOutDays == 1 ? "looks" : "look") half logged \(energy.leftOutDays == 1 ? "was" : "were") left out.")
    }

    private func target(_ check: CalorieCheck) -> some View {
        ReportCard(title: "Your target") {
            ReportLine(name: "Now", value: "\(kcal(check.targetKcal)) a day")
            if let accepted {
                Label("Saved. Your target is now \(kcal(accepted)) a day.", systemImage: "checkmark.circle.fill")
                    .font(.subheadline).foregroundStyle(Theme.good)
                Text("It stays there until you change it. \"Reset to recommended\" in Profile & Goals takes it back.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if let suggested = check.suggestedKcal {
                if ignored {
                    Text("Your target stays as it is.").font(.subheadline)
                } else {
                    suggestion(suggested, check)
                }
            } else if let text = check.adviceText {
                Text(text).font(.subheadline)
            }
            if let saveError { Text(saveError).font(.footnote).foregroundStyle(Theme.bad) }
        }
    }

    @ViewBuilder private func suggestion(_ suggested: Double, _ check: CalorieCheck) -> some View {
        ReportLine(name: "Suggested", value: "\(kcal(suggested)) a day")
        if let text = check.adviceText { Text(text).font(.subheadline) }
        Text("Protein, carbs and fat change along with it. Your other limits stay the same.").font(.caption).foregroundStyle(.secondary)
        if takesDiabetesCare {
            CareNote(text: "If you take insulin or other diabetes medicine, talk to your care team before you change how much you eat. Your doses may need to change too.")
        }
        Button { Task { await accept(suggested, check) } } label: {
            Group {
                if saving { ProgressView() } else { Text("Use \(kcal(suggested))") }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent).tint(Theme.accent).disabled(saving)
        Button { ignored = true } label: { Text("Keep my target").frame(maxWidth: .infinity) }
            .buttonStyle(.bordered).disabled(saving)
    }

    private var takesDiabetesCare: Bool {
        app.profile.map { !Set($0.conditions).isDisjoint(with: ["t1_diabetes", "t2_diabetes"]) } ?? false
    }

    private var footnotes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Medicines such as steroids or water tablets, illness, breastfeeding and your menstrual cycle can move your weight too. If one of these applies, don't go by this number.")
            Text("NutraVision is not medical advice. Talk to your doctor before changing your diet.")
        }
        .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func kcal(_ value: Double, to step: Double = 1) -> String {
        TrendNutrient.calories.format((value / step).rounded() * step)
    }

    // MARK: Actions

    private func load() async {
        guard let profile = app.profile else { return }
        do {
            let fresh = try await Backend.shared.calorieCheck(for: profile)
            if Task.isCancelled { return }
            if fresh.suggestedKcal != check?.suggestedKcal { ignored = false }
            check = fresh
            loadError = nil
        } catch {
            if Task.isCancelled { return }
            loadError = error.localizedDescription
        }
    }

    private func accept(_ kcal: Double, _ check: CalorieCheck) async {
        saving = true
        saveError = nil
        do {
            try await app.useCheckedTarget(kcal, insteadOf: check.targetKcal)
            accepted = kcal
        } catch {
            saveError = error.localizedDescription
        }
        saving = false
    }
}
