import Foundation

/// What a community post is about: four general topics, then one for each condition in the catalog.
/// The database has the same list (migration 0012), and supabase/tests/community.test.mjs compares them.
public struct CommunityTopic: Identifiable, Hashable, Sendable {
  public let id: String
  public let title: String
  public let icon: String

  public static let general = CommunityTopic(id: "general", title: "General", icon: "bubble.left.and.bubble.right")

  public static let all: [CommunityTopic] = [
    general,
    CommunityTopic(id: "journey", title: "My journey", icon: "figure.walk"),
    CommunityTopic(id: "recipes", title: "Recipes", icon: "fork.knife"),
    CommunityTopic(id: "motivation", title: "Motivation", icon: "sparkles"),
  ] + ConditionCatalog.all.filter { $0.id != "general" }.map { CommunityTopic(id: $0.id, title: $0.name, icon: $0.icon) }

  /// General for one this version of the app doesn't know.
  public static func topic(id: String) -> CommunityTopic { all.first { $0.id == id } ?? general }
}

/// Notices when someone writes about suicide, self-harm or an eating-disorder crisis, so the app can show where to get
/// help before it's posted. It runs on the iPhone; nothing is stored or sent, and it never stops anyone from posting.
/// Showing the note once too often does no harm, so the list leans that way.
public enum CrisisSupport {
  private static let phrases = [
    "suicide", "suicidal", "kill myself", "killing myself", "end my life", "ending my life", "end it all", "take my own life",
    "taking my own life", "want to die", "wanna die", "wish i was dead", "wish i were dead", "better off dead", "better off without me",
    "no reason to live", "dont want to live", "dont want to be alive", "dont want to be here anymore", "cant go on",
    "self harm", "selfharm", "self harming", "hurt myself", "hurting myself", "harm myself", "harming myself", "cutting myself", "overdose",
    "starve myself", "starving myself", "purge", "purging", "make myself throw up", "making myself throw up", "make myself vomit",
    "making myself vomit", "make myself sick", "making myself sick", "abusing laxatives", "stopped eating", "anorexia", "bulimia",
  ]

  public static func isNeeded(_ text: String) -> Bool {
    // Words only: "Don’t" and "don't" become "dont", and "self-harm" becomes "self harm".
    let words = text.lowercased()
      .replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
      .split { !$0.isLetter }.joined(separator: " ")
    let padded = " \(words) "
    return phrases.contains { padded.contains(" \($0) ") }
  }
}
