import SwiftUI

/// Where to reach the people who run the community.
enum CommunityHelp {
    static let email = "nutravision7@gmail.com"
    static let emailURL = URL(string: "mailto:nutravision7@gmail.com")!
}

/// The rules, as rows for the join screen and the settings.
struct GuidelineRows: View {
    var body: some View {
        row("heart", "Be kind", "We have no tolerance for insults, hate, threats, sexual content or spam. Posts that break the rules are removed, and people who post them are banned.")
        row("eye.slash", "Don't share what identifies you", "Everyone in the community can read what you post. Leave out your real name, address, phone number, workplace and clinic, and never write about someone else's health by name.")
        row("stethoscope", "Other members aren't doctors", "What you read here is personal experience, not medical advice. Ask your doctor before you change your diet, medicine or treatment.")
        row("phone", "In an emergency", "Don't wait for an answer here: call your local emergency number (911 in the US). If you're thinking about hurting yourself, call or text 988 in the US.")
        row("flag", "Report and block", "You can report any post or reply, and block anyone. We look at every report within 24 hours.")
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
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

/// Pick a name and agree to the guidelines.
struct CommunityJoinView: View {
    let model: CommunityModel
    @State private var name = ""
    @State private var agreed = false
    @State private var joining = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Text("Talk with other patients about your health and your journey.")
            }
            Section("Guidelines") { GuidelineRows() }
            Section {
                TextField("Display name", text: $name)
                    .textInputAutocapitalization(.words).autocorrectionDisabled()
            } header: {
                Text("Choose a display name")
            } footer: {
                Text("This is all other members see about you. Make one up, such as SunnyWalker, and don't use your real name. You can't change it later without leaving the community.")
            }
            Section {
                Toggle("I agree to the guidelines", isOn: $agreed)
                Link("Privacy policy", destination: AppLinks.privacyPolicy)
            }
            Section {
                Button {
                    Task { await join() }
                } label: {
                    HStack {
                        Text("Join the community")
                        if joining { Spacer(); ProgressView() }
                    }
                }
                .disabled(joining || !agreed || name.trimmingCharacters(in: .whitespaces).count < 3)
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            }
        }
        .keyboardDoneButton()
    }

    private func join() async {
        joining = true
        error = nil
        defer { joining = false }
        do {
            try await Backend.shared.joinCommunity(name: name)
            await model.loadStatus()
            error = model.error
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// The user's name, the guidelines, who they blocked, and leaving.
struct CommunitySettingsView: View {
    let model: CommunityModel
    @Environment(\.dismiss) private var dismiss
    @State private var blocked: [BlockedMember] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var confirmingLeave = false
    @State private var leaving = false

    var body: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            Section {
                LabeledContent("Your display name", value: model.status?.displayName ?? "")
            }
            Section {
                if blocked.isEmpty { EmptyNote("Nobody", loaded: loaded, failed: error != nil) }
                ForEach(blocked) { member in
                    HStack {
                        Text(member.name)
                        Spacer()
                        Button("Unblock") { Task { await unblock(member) } }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Unblock \(member.name)")
                    }
                }
            } header: {
                Text("People you blocked")
            } footer: {
                Text("You and the people you block don't see each other's posts and replies.")
            }
            Section("Guidelines") { GuidelineRows() }
            Section("Contact") {
                Link(CommunityHelp.email, destination: CommunityHelp.emailURL)
            }
            Section {
                Button("Leave the community", role: .destructive) { confirmingLeave = true }.disabled(leaving)
            } footer: {
                Text("Deletes your posts, your replies and your display name. The rest of your account stays.")
            }
        }
        .navigationTitle("Community settings")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .alert("Leave the community?", isPresented: $confirmingLeave) {
            Button("Leave", role: .destructive) { Task { await leave() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your posts and replies are deleted. This can't be undone.")
        }
    }

    private func load() async {
        do {
            blocked = try await Backend.shared.blockedMembers()
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
        loaded = true
    }

    private func unblock(_ member: BlockedMember) async {
        do {
            try await Backend.shared.unblockMember(member)
            blocked.removeAll { $0.id == member.id }
            await model.reload()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func leave() async {
        leaving = true
        defer { leaving = false }
        do {
            try await Backend.shared.leaveCommunity()
            dismiss()
            await model.left()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
