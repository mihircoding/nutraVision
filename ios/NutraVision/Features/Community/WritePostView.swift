import NutraCore
import SwiftUI

/// Write a post, or change one of the user's own.
struct WritePostView: View {
    @Environment(\.dismiss) private var dismiss
    private let editing: CommunityPost?
    /// Gets the topic it was posted under.
    private let onSaved: (String) async -> Void
    @State private var topic: String
    @State private var title: String
    @State private var text: String
    @State private var retry = RetryID()
    @State private var offeringHelp = false
    @State private var saving = false
    @State private var error: String?

    init(topic: String, onSaved: @escaping (String) async -> Void) {
        editing = nil
        self.onSaved = onSaved
        _topic = State(initialValue: topic)
        _title = State(initialValue: "")
        _text = State(initialValue: "")
    }

    init(editing post: CommunityPost, onSaved: @escaping () async -> Void) {
        editing = post
        self.onSaved = { _ in await onSaved() }
        _topic = State(initialValue: post.topic)
        _title = State(initialValue: post.title)
        _text = State(initialValue: post.body)
    }

    private var button: String { editing == nil ? "Post" : "Save" }
    private var isComplete: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if editing == nil {
                    Picker("Topic", selection: $topic) {
                        ForEach(CommunityTopic.all) { Text($0.title).tag($0.id) }
                    }
                }
                Section {
                    TextField("Title", text: $title)
                    TextField("What's on your mind?", text: $text, axis: .vertical)
                        .lineLimit(5...15)
                        .accessibilityIdentifier("community-post-text")
                } footer: {
                    Text("Everyone in the community can read this. Leave out your real name and anything else that says who you are.")
                }
                if let error {
                    Section { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
                }
            }
            .navigationTitle(editing == nil ? "New post" : "Edit post")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(button) {
                        if CrisisSupport.isNeeded("\(title) \(text)") { offeringHelp = true } else { save() }
                    }
                    .disabled(saving || !isComplete)
                }
            }
            .sheet(isPresented: $offeringHelp) { CrisisNoteView(button: button) { save() } }
            .interactiveDismissDisabled(!text.isEmpty)
        }
    }

    private func save() {
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                if let editing {
                    try await Backend.shared.editCommunityPost(id: editing.id, title: title, body: text)
                } else {
                    let id = retry.id(for: "\(topic)\n\(title)\n\(text)")
                    try await Backend.shared.addCommunityPost(id: id, topic: topic, title: title, body: text)
                }
                await onSaved(topic)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// Shown before posting when the text sounds like a crisis. It doesn't stop anyone, and nothing about it is stored.
struct CrisisNoteView: View {
    @Environment(\.dismiss) private var dismiss
    /// The label of the button that goes on, such as "Post".
    let button: String
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "heart.fill").font(.system(size: 44)).foregroundStyle(Theme.accent).accessibilityHidden(true)
                Text("You don't have to go through this alone").font(.title2.bold()).multilineTextAlignment(.center)
                Text("If you're thinking about hurting yourself, or an eating disorder is putting you in danger, please talk to someone now. In the US, call or text 988: it's free, private and open day and night. Anywhere else, call your local emergency number.")
                    .multilineTextAlignment(.center)
                Link(destination: URL(string: "tel:988")!) { Text("Call 988").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                Link(destination: URL(string: "sms:988")!) { Text("Text 988").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                Text("You can still share this with the community. Members care, but they aren't trained to help in a crisis and may not see it in time.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(button) {
                    dismiss()
                    onContinue()
                }
                Button("Keep editing") { dismiss() }
            }
            .controlSize(.large)
            .tint(Theme.accent)
            .padding(24)
        }
    }
}
