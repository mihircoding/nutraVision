import NutraCore
import SwiftUI

/// One post with its replies, and a field to answer.
struct CommunityPostView: View {
    let postId: UUID
    let model: CommunityModel
    @Environment(\.dismiss) private var dismiss
    @State private var post: CommunityPost?
    @State private var replies: [CommunityReply] = []
    @State private var hasMore = false
    /// Loading failed: shown at the top, with a Retry.
    @State private var error: String?
    /// Something the user did failed: shown at the bottom, which is in view however long the thread is.
    @State private var actionError: String?
    @State private var draft = ""
    @State private var retry = RetryID()
    @State private var offeringHelp = false
    @State private var busy = false
    @State private var editing = false
    @State private var reporting: CommunityTarget?
    @State private var deleting: CommunityTarget?
    @State private var blocking: CommunityTarget?

    var body: some View {
        content
            .navigationTitle(post.map { CommunityTopic.topic(id: $0.topic).title } ?? "Post")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let post {
                    ToolbarItem(placement: .primaryAction) {
                        actions(CommunityTarget(id: post.id, isReply: false, author: post.author), mine: post.mine, label: "Post options")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    if let actionError {
                        Text(actionError).font(.footnote).foregroundStyle(Theme.bad)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal).padding(.top, 8)
                            .background(.bar)
                    }
                    if post?.hidden == false { replyBar }
                }
            }
            .task { if post == nil { await load() } }
            .refreshable { await load() }
            .sheet(isPresented: $editing) {
                if let post { WritePostView(editing: post) { await load() } }
            }
            .sheet(isPresented: $offeringHelp) { CrisisNoteView(button: "Post") { Task { await sendReply() } } }
            .sheet(item: $reporting) { target in
                ReportView(target: target) { await afterBlocking(target) }
            }
            .alert("Delete this?", isPresented: isShown($deleting), presenting: deleting) { target in
                Button("Delete", role: .destructive) { Task { await delete(target) } }
                Button("Cancel", role: .cancel) {}
            } message: { target in
                Text(target.isReply ? "Your reply is deleted for everyone." : "Your post and its replies are deleted for everyone.")
            }
            .alert("Block \(blocking?.author ?? "")?", isPresented: isShown($blocking), presenting: blocking) { target in
                Button("Block", role: .destructive) { Task { await block(target) } }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("You won't see each other's posts and replies. They aren't told.")
            }
    }

    private func isShown(_ target: Binding<CommunityTarget?>) -> Binding<Bool> {
        Binding(get: { target.wrappedValue != nil }, set: { if !$0 { target.wrappedValue = nil } })
    }

    // MARK: Rows

    private var content: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            if let post {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(post.title).font(.title3.bold())
                        CommunityByline(author: post.author, date: post.createdAt, mine: post.mine, edited: post.edited)
                        Text(post.body).textSelection(.enabled)
                        if post.hidden { HiddenNote() }
                    }
                    supportRow(post)
                }
                Section("Replies") {
                    if replies.isEmpty { Text("No replies yet").foregroundStyle(.secondary) }
                    ForEach(replies) { replyRow($0) }
                    if hasMore {
                        Button("Show more replies") { Task { await loadMore() } }.disabled(busy)
                    }
                }
            } else if error == nil {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func supportRow(_ post: CommunityPost) -> some View {
        if post.mine {
            Label(supportText(post), systemImage: "heart").foregroundStyle(.secondary)
        } else {
            Button {
                Task { await support(post) }
            } label: {
                Label(supportText(post), systemImage: post.reacted ? "heart.fill" : "heart")
            }
            .disabled(busy)
            .accessibilityHint(post.reacted ? "Takes back your support" : "Shows the author your support")
        }
    }

    private func supportText(_ post: CommunityPost) -> String {
        post.reactions == 0 ? (post.mine ? "No support yet" : "Support") : "Support · \(post.reactions)"
    }

    private func replyRow(_ reply: CommunityReply) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                CommunityByline(author: reply.author, date: reply.createdAt, mine: reply.mine)
                Text(reply.body).textSelection(.enabled)
                if reply.hidden { HiddenNote() }
            }
            Spacer()
            actions(CommunityTarget(id: reply.id, isReply: true, author: reply.author), mine: reply.mine,
                    label: "Options for the reply by \(reply.author)")
                .buttonStyle(.borderless)  // or a tap anywhere in the row opens it
        }
    }

    private func actions(_ target: CommunityTarget, mine: Bool, label: String) -> some View {
        Menu {
            if mine {
                if !target.isReply && post?.hidden == false { Button("Edit", systemImage: "pencil") { editing = true } }
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = target }
            } else {
                Button("Report", systemImage: "flag") { reporting = target }
                Button("Block \(target.author)", systemImage: "hand.raised", role: .destructive) { blocking = target }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel(label)
    }

    private var replyBar: some View {
        HStack(alignment: .bottom) {
            TextField("Write a reply", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("community-reply-text")
            Button("Send") {
                if CrisisSupport.isNeeded(draft) { offeringHelp = true } else { Task { await sendReply() } }
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: Loading and changes

    private func load() async {
        do {
            let post = try await Backend.shared.communityPost(id: postId)
            let page = try await Backend.shared.communityReplies(postId: postId)
            show(post)
            replies = page
            hasMore = page.count == Backend.communityRepliesPage
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }

    private func show(_ post: CommunityPost) {
        self.post = post
        model.update(post)
    }

    private func loadMore() async {
        await working {
            let page = try await Backend.shared.communityReplies(postId: postId, after: replies.last)
            replies += page
            hasMore = page.count == Backend.communityRepliesPage
        }
    }

    private func sendReply() async {
        let text = draft
        await working {
            try await Backend.shared.addCommunityReply(id: retry.id(for: text), postId: postId, body: text)
            retry.sent()
            if draft == text { draft = "" }  // not what was typed while it was sending
            do {
                // Everything up to the new one, which is the last.
                repeat {
                    let page = try await Backend.shared.communityReplies(postId: postId, after: replies.last)
                    replies += page
                    hasMore = page.count == Backend.communityRepliesPage
                } while hasMore
                show(try await Backend.shared.communityPost(id: postId))
            } catch {
                self.error = error.localizedDescription  // the reply was sent; only showing it failed
            }
        }
    }

    private func support(_ post: CommunityPost) async {
        await working {
            try await Backend.shared.supportCommunityPost(id: post.id, !post.reacted)
            show(try await Backend.shared.communityPost(id: post.id))
        }
    }

    private func delete(_ target: CommunityTarget) async {
        await working {
            try await Backend.shared.deleteFromCommunity(target)
            if target.isReply {
                replies.removeAll { $0.id == target.id }
                show(try await Backend.shared.communityPost(id: postId))
            } else {
                dismiss()
                model.remove(postId: target.id)
            }
        }
    }

    private func block(_ target: CommunityTarget) async {
        await working {
            try await Backend.shared.blockAuthor(of: target)
            await afterBlocking(target)
        }
    }

    /// The person's posts and replies are gone from here on.
    private func afterBlocking(_ target: CommunityTarget) async {
        if target.author == post?.author { dismiss() } else { await load() }
        await model.reload()
    }

    private func working(_ change: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        actionError = nil
        defer { busy = false }
        do {
            try await change()
        } catch {
            actionError = error.localizedDescription
            AccessibilityNotification.Announcement(error.localizedDescription).post()
        }
    }
}

/// Tell the moderators about a post or reply, and block its author if wanted.
struct ReportView: View {
    let target: CommunityTarget
    let onBlocked: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason?
    @State private var note = ""
    @State private var alsoBlock = false
    @State private var reported = false
    @State private var sending = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if reported {
                    Section {
                        Label("Thank you. We'll look at it within 24 hours.", systemImage: "checkmark.circle.fill")
                    }
                } else {
                    Section("What's wrong?") {
                        Picker("Reason", selection: $reason) {
                            ForEach(ReportReason.allCases) { Text($0.title).tag(ReportReason?.some($0)) }
                        }
                        .pickerStyle(.inline).labelsHidden()
                    }
                    Section {
                        TextField("Anything we should know? (optional)", text: $note, axis: .vertical).lineLimit(1...4)
                        Toggle("Also block \(target.author)", isOn: $alsoBlock)
                    } footer: {
                        Text("\(target.author) isn't told who reported them.")
                    }
                }
                if reason == .selfHarm {
                    Section {
                        Label("If someone is in danger right now, don't wait for us. Encourage them to call or text 988 in the US, or their local emergency number.",
                              systemImage: "phone")
                    }
                }
                if let error {
                    Section { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
                }
            }
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                if reported {
                    ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } }
                } else {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Send") { Task { await send() } }.disabled(sending || reason == nil)
                    }
                }
            }
        }
    }

    private func send() async {
        guard let reason else { return }
        sending = true
        error = nil
        defer { sending = false }
        do {
            try await Backend.shared.reportToCommunity(target, reason: reason, note: note)
            if alsoBlock {
                try await Backend.shared.blockAuthor(of: target)
                dismiss()
                await onBlocked()
            } else {
                reported = true
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
