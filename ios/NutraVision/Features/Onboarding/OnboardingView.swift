import NutraCore
import SwiftUI

/// Patient setup: body, then conditions and goal, then editable targets.
struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @State private var draft: ProfileRow?
    @State private var step = 0
    @State private var saving = false
    @State private var error: String?
    @State private var confirmingDelete = false

    var body: some View {
        NavigationStack {
            if let binding = Binding($draft) {
                Form {
                    switch step {
                    case 0: BodySection(draft: binding)
                    case 1:
                        ConditionsSection(draft: binding)
                        GoalSection(draft: binding)
                    default: TargetsSection(draft: binding)
                    }
                    if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
                    HStack {
                        if step > 0 { Button("Back") { step -= 1 } }
                        Spacer()
                        if step < 2 {
                            Button("Next") {
                                Task {
                                    await Keyboard.commit()
                                    if let draft, bodyComplete(draft) { step = min(step + 1, 2) }
                                }
                            }.disabled(!bodyComplete(binding.wrappedValue))
                        } else {
                            Button {
                                saving = true
                                Task {
                                    await Keyboard.commit()
                                    if let draft { await finish(draft) } else { saving = false }
                                }
                            } label: {
                                if saving { ProgressView() } else { Text("Finish") }
                            }
                            .disabled(saving)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    // The account exists from sign-up on, so it can be deleted before setup is finished too.
                    Section {
                        Button("Delete account", role: .destructive) { confirmingDelete = true }.disabled(saving)
                    }
                    .confirmationDialog("Delete your account?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("Delete account and all data", role: .destructive) { Task { await deleteAccount() } }
                    } message: {
                        Text("This can't be undone.")
                    }
                }
                .navigationTitle("Step \(step + 1) of 3")
                .keyboardDoneButton()
                .onChange(of: draft) { _, _ in draft?.recomputeTargets() }
                .toolbar {
                    // Otherwise a new account (or someone who signed in to the wrong one) has no way out.
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Sign out") {
                            Task {
                                do { try await Backend.shared.signOut() } catch { self.error = error.localizedDescription }
                            }
                        }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .onAppear { if draft == nil { draft = app.profile.map(seed) } }
    }

    /// Fresh patients have no body data; the date picker shows 1990-01-01, so store that as the starting value.
    private func seed(_ profile: ProfileRow) -> ProfileRow {
        var p = profile
        if p.birthDate == nil { p.birthDate = "1990-01-01" }
        p.recomputeTargets()
        return p
    }

    private func bodyComplete(_ p: ProfileRow) -> Bool {
        p.hasUsableBody && p.birthDate != nil
    }

    private func deleteAccount() async {
        saving = true
        error = nil
        // On success the auth listener shows the welcome screen.
        do { try await Backend.shared.deleteAccount() } catch { self.error = error.localizedDescription }
        saving = false
    }

    private func finish(_ profile: ProfileRow) async {
        saving = true
        error = nil
        do {
            try await app.saveProfile(profile)
            // The first weigh-in, so the weight chart starts from today. Best effort: setup is done either way.
            if let kg = profile.weightKg,
               (try? await Backend.shared.insertWeight(WeightLogRow(userId: profile.id, measuredAt: Date(), weightKg: kg,
                                                                    source: .manual, healthkitUuid: nil))) != nil {
                app.weightsVersion += 1
            }
        } catch {
            self.error = error.localizedDescription
        }
        saving = false
    }
}
