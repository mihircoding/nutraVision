import NutraCore
import SwiftUI

/// The community: the feed for members, the join screen for everyone else who may use it. Use as a link's destination.
struct CommunityView: View {
    @Environment(AppModel.self) private var app
    @State private var model = CommunityModel()

    var body: some View {
        Group {
            switch model.status?.status {
            case nil:
                if let error = model.error {
                    List { InlineError(message: error) { Task { await model.loadStatus() } } }
                } else {
                    ProgressView()
                }
            case "joined"?:
                CommunityFeedView(model: model)
            case "new"?:
                CommunityJoinView(model: model)
            case "no_birth_date"?:
                ContentUnavailableView {
                    Label("Add your birth date first", systemImage: "calendar")
                } description: {
                    Text("The community is for people aged 18 or over.")
                } actions: {
                    if let profile = app.profile {
                        NavigationLink("Profile & Goals") { ProfileGoalsView(profile: profile) }.buttonStyle(.borderedProminent)
                    }
                }
            case "under_18"?:
                ContentUnavailableView("For people aged 18 or over", systemImage: "person.2",
                                       description: Text("You can join the community when you're 18."))
            case "banned"?:
                BannedView()
            default:
                ContentUnavailableView("For patients only", systemImage: "person.2",
                                       description: Text("The community is a place for patients to talk to each other."))
            }
        }
        .navigationTitle("Community")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Again after coming back from Profile & Goals.
            if model.status?.status != "joined" { await model.loadStatus() }
        }
    }
}

private struct BannedView: View {
    @State private var confirmingDelete = false
    @State private var message: String?

    var body: some View {
        ContentUnavailableView {
            Label("You can't use the community", systemImage: "hand.raised")
        } description: {
            Text(message ?? "Something you posted broke the community guidelines. If you think this is a mistake, write to us.")
        } actions: {
            Link(CommunityHelp.email, destination: CommunityHelp.emailURL)
            Button("Delete my posts and replies", role: .destructive) { confirmingDelete = true }
        }
        .alert("Delete everything you wrote in the community?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) {
                Task {
                    do {
                        try await Backend.shared.leaveCommunity()
                        message = "Your posts and replies are deleted."
                    } catch {
                        message = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// What the community screens share: whether the user is a member, and the feed.
@Observable
@MainActor
final class CommunityModel {
    private(set) var status: CommunityStatus?
    private(set) var posts: [CommunityPost] = []
    private(set) var loaded = false
    private(set) var hasMore = false
    private(set) var loadingMore = false
    var error: String?
    /// nil = every topic.
    var topic: String?

    func loadStatus() async {
        do {
            status = try await Backend.shared.communityStatus()
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }

    /// The newest posts of the chosen topic.
    func reload() async {
        let wanted = topic
        do {
            let page = try await Backend.shared.communityFeed(topic: wanted)
            guard topic == wanted else { return }  // another topic was chosen meanwhile
            posts = page
            hasMore = page.count == Backend.communityFeedPage
            error = nil
            loaded = true
        } catch {
            if Task.isCancelled || topic != wanted { return }
            self.error = error.localizedDescription
            loaded = true
        }
    }

    func chooseTopic() async {
        posts = []
        hasMore = false
        loaded = false
        await reload()
    }

    func loadMore() async {
        guard !loadingMore, let last = posts.last else { return }
        let wanted = topic
        loadingMore = true
        defer { loadingMore = false }
        do {
            let page = try await Backend.shared.communityFeed(topic: wanted, before: last)
            guard topic == wanted, posts.last?.id == last.id else { return }
            posts += page
            hasMore = page.count == Backend.communityFeedPage
            error = nil
        } catch {
            if Task.isCancelled || topic != wanted { return }
            self.error = error.localizedDescription
        }
    }

    /// Keeps the feed in step with a post that was opened, without losing the place in the list.
    func update(_ post: CommunityPost) {
        if let i = posts.firstIndex(where: { $0.id == post.id }) { posts[i] = post }
    }

    func remove(postId: UUID) { posts.removeAll { $0.id == postId } }

    /// After the user left: back to the join screen.
    func left() async {
        posts = []
        loaded = false
        hasMore = false
        topic = nil
        status = nil
        await loadStatus()
    }
}
