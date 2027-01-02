import NutraCore
import SwiftUI

/// Posts about one topic or all of them, newest first.
struct CommunityFeedView: View {
    @Bindable var model: CommunityModel
    @State private var writing = false

    var body: some View {
        List {
            Section {
                Picker("Topic", selection: $model.topic) {
                    Text("All topics").tag(String?.none)
                    ForEach(CommunityTopic.all) { Label($0.title, systemImage: $0.icon).tag(String?.some($0.id)) }
                }
            } footer: {
                Text("Other members aren't doctors, and this isn't medical advice. In an emergency, call your local emergency number.")
            }
            if let error = model.error {
                Section { InlineError(message: error) { Task { await model.reload() } } }
            }
            if !model.loaded {
                Section { ProgressView().frame(maxWidth: .infinity) }
            } else if model.posts.isEmpty && model.error == nil {
                ContentUnavailableView {
                    Label("No posts yet", systemImage: "bubble.left.and.bubble.right")
                } description: {
                    Text("Be the first: say hello, ask a question or share how it's going.")
                } actions: {
                    Button("Write a post") { writing = true }.buttonStyle(.borderedProminent)
                }
            }
            Section {
                ForEach(model.posts) { post in
                    NavigationLink { CommunityPostView(postId: post.id, model: model) } label: { CommunityPostRow(post: post) }
                }
                if model.hasMore {
                    Button {
                        Task { await model.loadMore() }
                    } label: {
                        HStack {
                            Text("Show older posts")
                            if model.loadingMore { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(model.loadingMore)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                NavigationLink { CommunitySettingsView(model: model) } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Community settings")
                Button { writing = true } label: { Image(systemName: "square.and.pencil") }
                    .accessibilityLabel("New post")
            }
        }
        .sheet(isPresented: $writing) {
            WritePostView(topic: model.topic ?? CommunityTopic.general.id) { topic in
                // Under another topic's filter the new post would be missing, as if it hadn't been sent.
                if let shown = model.topic, shown != topic { model.topic = topic } else { await model.reload() }
            }
        }
        // Not .task(id: topic): that would also reload, and lose the place in the list, on coming back from a post.
        .onChange(of: model.topic) { Task { await model.chooseTopic() } }
        .task { if !model.loaded { await model.reload() } }
        .refreshable { await model.reload() }
    }
}

struct CommunityPostRow: View {
    let post: CommunityPost

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(post.title).font(.headline)
            CommunityByline(author: post.author, date: post.createdAt, mine: post.mine)
            Text(post.body).font(.subheadline).lineLimit(3)
            if post.hidden { HiddenNote() }
            HStack(spacing: 12) {
                Text(CommunityTopic.topic(id: post.topic).title)
                Label("\(post.reactions)", systemImage: "heart").accessibilityLabel("Support: \(post.reactions)")
                Label("\(post.replies)", systemImage: "bubble.right").accessibilityLabel("Replies: \(post.replies)")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CommunityByline: View {
    let author: String
    let date: Date
    let mine: Bool
    var edited = false

    var body: some View {
        Text(line).font(.caption).foregroundStyle(.secondary)
    }

    private var line: String {
        let name = mine ? "\(author) (you)" : author
        // Never "in 2 minutes", when the phone's clock is behind the server's.
        let when = min(date, Date()).formatted(.relative(presentation: .named))
        return edited ? "\(name) · \(when) · edited" : "\(name) · \(when)"
    }
}

/// Shown only to the author.
struct HiddenNote: View {
    var body: some View {
        Label("Hidden from others while we check it", systemImage: "eye.slash").font(.caption).foregroundStyle(Theme.moderation)
    }
}
