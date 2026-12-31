import NutraCore
import SwiftUI

/// Doctor: send a patient new targets, a diet plan or a note. The patient accepts or declines.
struct SendRecommendationView: View {
    let patient: ProfileRow

    @Environment(\.dismiss) private var dismiss
    @State private var kind = RecommendationKind.targets
    @State private var targets: Targets
    @State private var plan: DietPlanDraft
    @State private var message = ""
    @State private var sending = false
    @State private var planEdited = false
    @State private var confirming = false
    @State private var error: String?

    init(patient: ProfileRow) {
        self.patient = patient
        let primary = ConditionCatalog.condition(id: ConditionCatalog.primaryId(patient.conditions))
        _targets = State(initialValue: patient.targets)
        // Sample plans reuse the same food (and id) across meals; list rows need unique ids.
        var meals = primary.samplePlan
        for m in meals.indices {
            for i in meals[m].items.indices { meals[m].items[i].id = UUID() }
        }
        _plan = State(initialValue: DietPlanDraft(name: "\(primary.name) plan", conditionId: primary.id, notes: "",
                                                  targets: patient.targets, meals: meals))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        Text("Targets").tag(RecommendationKind.targets)
                        Text("Diet plan").tag(RecommendationKind.dietPlan)
                        Text("Note").tag(RecommendationKind.note)
                    }
                    .pickerStyle(.segmented)
                }
                switch kind {
                case .targets: targetsSection
                case .dietPlan: planSections
                case .note: EmptyView()
                }
                Section(kind == .note ? "Note" : "Message (optional)") {
                    TextField("Message to the patient", text: $message, axis: .vertical).lineLimit(2...6)
                }
                if let error {
                    Section { InlineError(message: error) { send() } }
                }
            }
            .keyboardDoneButton()
            .navigationTitle("For \(patient.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Send these targets?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Send anyway") { send() }
                Button("Go back", role: .cancel) {}
            } message: {
                Text("Unusual for a day: \(unusual.joined(separator: ", ")).")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        sending = true
                        Task {
                            await Keyboard.commit()  // or the patient gets the number from before the last edit
                            if unusual.isEmpty {
                                send()
                            } else {
                                sending = false
                                confirming = true
                            }
                        }
                    }.disabled(sending || !canSend)
                }
            }
        }
    }

    /// Numbers that are probably a slip; the patient's limits and warnings would follow them.
    private var unusual: [String] {
        switch kind {
        case .targets: return targets.unusual
        case .dietPlan: return plan.targets.unusual
        case .note: return []
        }
    }

    private var canSend: Bool {
        switch kind {
        case .note: return !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .dietPlan: return !plan.name.trimmingCharacters(in: .whitespaces).isEmpty
        case .targets: return true
        }
    }

    private var targetsSection: some View {
        Section("New daily targets") {
            field("Calories (kcal)", \.kcal)
            field("Protein (g)", \.proteinG)
            field("Carbs (g)", \.carbsG)
            field("Fat (g)", \.fatG)
            field("Saturated fat (g)", \.satFatG)
            field("Sodium (mg)", \.sodiumMg)
            field("Fiber (g)", \.fiberG)
        }
    }

    /// The number to send, with the patient's current one under the name once they differ.
    private func field(_ title: String, _ path: WritableKeyPath<Targets, Double>) -> some View {
        let now = patient.targets[keyPath: path]
        return HStack {
            VStack(alignment: .leading) {
                Text(title)
                if now != targets[keyPath: path] {
                    Text("Now \(now.formatted(.number.precision(.fractionLength(0...1))))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            TextField(title, value: $targets.held(path), format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 100)
        }
    }

    @ViewBuilder
    private var planSections: some View {
        Section("Plan") {
            NavigationLink {
                DietPlanEditorView(plan: planRow) { edited in
                    plan = DietPlanDraft(name: edited.name, conditionId: plan.conditionId, notes: plan.notes,
                                         targets: edited.targets, meals: edited.meals)
                    planEdited = true
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.name)
                    Text(planEdited ? "Includes your changes. Tap to edit again."
                         : "The \(ConditionCatalog.condition(id: plan.conditionId).name) sample plan, unchanged. Tap to edit.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// The draft as a plan row for the shared editor; the editor hands the edits back instead of saving.
    private var planRow: DietPlanRow {
        DietPlanRow(userId: patient.id, authorId: Backend.shared.userId ?? patient.id, conditionId: plan.conditionId,
                    name: plan.name, notes: plan.notes, targets: plan.targets, meals: plan.meals, isActive: false)
    }

    private func send() {
        guard let doctorId = Backend.shared.userId else {
            error = "You are signed out. Sign in again to send."
            sending = false
            return
        }
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        var payload = RecommendationPayload()
        switch kind {
        case .targets: payload.targets = targets
        case .dietPlan: payload.dietPlan = plan
        case .note: break
        }
        let rec = RecommendationRow(doctorId: doctorId, patientId: patient.id, kind: kind, payload: payload,
                                    message: text.isEmpty ? nil : text)
        sending = true
        error = nil
        Task {
            defer { sending = false }
            do {
                try await Backend.shared.sendRecommendation(rec)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
