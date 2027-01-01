import Foundation
import NutraCore
import Supabase

// The community forum (migration 0012). Everything goes through database functions, which never return an account id:
// people are only known by the name they chose.

struct CommunityStatus: Decodable, Equatable, Sendable {
    /// joined, new, or why this account can't join: not_patient, no_birth_date, under_18 or banned.
    let status: String
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case status
        case displayName = "display_name"
    }
}

struct CommunityPost: Decodable, Identifiable, Equatable, Sendable {
    let id: UUID
    /// The order of posting; the last one on a page asks for the next page.
    let seq: Int
    let topic: String
    let title: String
    /// Only the start of it in the feed.
    let body: String
    let author: String
    let createdAt: Date
    let edited: Bool
    let mine: Bool
    /// Hidden from everyone else until a moderator looks at it. Only the author gets to see such a post.
    let hidden: Bool
    let reactions: Int
    let reacted: Bool
    let replies: Int

    enum CodingKeys: String, CodingKey {
        case id, seq, topic, title, body, author, edited, mine, hidden, reactions, reacted, replies
        case createdAt = "created_at"
    }
}

struct CommunityReply: Decodable, Identifiable, Equatable, Sendable {
    let id: UUID
    let seq: Int
    let body: String
    let author: String
    let createdAt: Date
    let mine: Bool
    let hidden: Bool

    enum CodingKeys: String, CodingKey {
        case id, seq, body, author, mine, hidden
        case createdAt = "created_at"
    }
}

struct BlockedMember: Decodable, Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
}

/// The reasons the database accepts.
enum ReportReason: String, CaseIterable, Identifiable, Sendable {
    case harassment, hate
    case selfHarm = "self_harm"
    case dangerousAdvice = "dangerous_advice"
    case sexual, spam
    case privateInfo = "private_info"
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .harassment: return "Insults or harassment"
        case .hate: return "Hate"
        case .selfHarm: return "Someone may be in danger"
        case .dangerousAdvice: return "Dangerous health advice"
        case .sexual: return "Sexual content"
        case .spam: return "Spam or selling"
        case .privateInfo: return "Someone's private information"
        case .other: return "Something else"
        }
    }
}

/// The post or reply that is being reported, or whose author is being blocked.
struct CommunityTarget: Identifiable, Equatable, Sendable {
    let id: UUID
    let isReply: Bool
    let author: String

    fileprivate var params: [String: AnyJSON] { [(isReply ? "which_reply" : "which_post"): .string(id.uuidString)] }
}

/// Keeps the id of a text that couldn't be sent, so sending it again can't post it twice.
struct RetryID {
    private var text: String?
    private var id = UUID()

    mutating func id(for text: String) -> UUID {
        if text != self.text {
            self.text = text
            id = UUID()
        }
        return id
    }

    mutating func sent() { text = nil }
}

extension Backend {
    static let communityFeedPage = 20
    static let communityRepliesPage = 50

    func communityStatus() async throws -> CommunityStatus { try await ask("status") }

    func joinCommunity(name: String) async throws {
        try await tell("join", ["new_name": .string(name), "accept_guidelines": .bool(true)])
    }

    /// Also deletes the user's posts and replies.
    func leaveCommunity() async throws { try await tell("leave") }

    /// Newest first. `topic` nil is every topic; `before` is the last post of the page before.
    func communityFeed(topic: String?, before: CommunityPost? = nil) async throws -> [CommunityPost] {
        try await ask("feed", ["only_topic": topic.map(AnyJSON.string) ?? .null,
                               "before_seq": before.map { AnyJSON.integer($0.seq) } ?? .null])
    }

    func communityPost(id: UUID) async throws -> CommunityPost {
        try await ask("read_post", ["which_post": .string(id.uuidString)])
    }

    /// Oldest first.
    func communityReplies(postId: UUID, after: CommunityReply? = nil) async throws -> [CommunityReply] {
        try await ask("read_replies", ["which_post": .string(postId.uuidString), "after_seq": .integer(after?.seq ?? 0)])
    }

    func addCommunityPost(id: UUID, topic: String, title: String, body: String) async throws {
        try await tell("add_post", ["new_id": .string(id.uuidString), "in_topic": .string(topic),
                                    "new_title": .string(title), "new_body": .string(body)])
    }

    func editCommunityPost(id: UUID, title: String, body: String) async throws {
        try await tell("edit_post", ["which_post": .string(id.uuidString), "new_title": .string(title), "new_body": .string(body)])
    }

    func addCommunityReply(id: UUID, postId: UUID, body: String) async throws {
        try await tell("add_reply", ["new_id": .string(id.uuidString), "which_post": .string(postId.uuidString), "new_body": .string(body)])
    }

    /// Only the user's own.
    func deleteFromCommunity(_ target: CommunityTarget) async throws { try await tell("delete", target.params) }

    func supportCommunityPost(id: UUID, _ supported: Bool) async throws {
        try await tell("react", ["which_post": .string(id.uuidString), "supported": .bool(supported)])
    }

    func reportToCommunity(_ target: CommunityTarget, reason: ReportReason, note: String) async throws {
        var params = target.params
        params["why"] = .string(reason.rawValue)
        params["details"] = .string(note)
        try await tell("report", params)
    }

    func blockAuthor(of target: CommunityTarget) async throws { try await tell("block", target.params) }

    func blockedMembers() async throws -> [BlockedMember] { try await ask("blocked") }

    func unblockMember(_ block: BlockedMember) async throws {
        try await tell("unblock", ["which_block": .string(block.id.uuidString)])
    }

    // MARK: Calling the functions

    private func ask<Answer: Decodable & Sendable>(_ function: String, _ params: [String: AnyJSON] = [:]) async throws -> Answer {
        try await run { () async throws -> Answer in
            do {
                return try await client.rpc("community_\(function)", params: params).execute().value
            } catch let error as PostgrestError where error.code == "PGRST202" {
                throw Self.noCommunityYet
            }
        }
    }

    private func tell(_ function: String, _ params: [String: AnyJSON] = [:]) async throws {
        try await run {
            do {
                try await client.rpc("community_\(function)", params: params).execute()
            } catch let error as PostgrestError where error.code == "PGRST202" {
                throw Self.noCommunityYet
            }
        }
    }

    /// Migration 0012 hasn't been run.
    private static var noCommunityYet: BackendError { .message("The community isn't available yet. Please try again later.") }
}
