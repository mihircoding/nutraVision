import Foundation

/// Which web pages the phone may open to import a recipe: ordinary https sites, never something on the home network.
public enum RecipeLink {
    public static let maxLength = 2000

    /// The link in what someone typed or pasted: "example.com/soup", or a shared text with a link in it. "http" becomes
    /// "https", so nothing is ever asked for in the open. Nil when there is no link we can use.
    public static func url(from text: String) -> URL? {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let typed = words.first { $0.lowercased().hasPrefix("https://") || $0.lowercased().hasPrefix("http://") }
            ?? (words.count == 1 && !words[0].contains("://") && !words[0].contains("@") ? "https://" + words[0] : nil)
        guard let typed, typed.count <= maxLength, var parts = URLComponents(string: typed) else { return nil }
        parts.scheme = "https"
        parts.fragment = nil
        guard let url = parts.url, isAllowed(url) else { return nil }
        return url
    }

    /// Also asked about every page a site sends the phone on to.
    public static func isAllowed(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true), parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil, parts.port == nil || parts.port == 443,
              url.absoluteString.count <= maxLength, let host = parts.host?.lowercased() else { return false }
        let labels = host.split(separator: ".").map(String.init)
        // No single names like "localhost" or "router", and no addresses like 192.168.0.1 or [::1].
        guard labels.count >= 2, let last = labels.last, !host.contains(":"), !last.allSatisfy(\.isNumber) else { return false }
        return !["local", "localhost", "internal", "lan", "home", "arpa", "test", "invalid"].contains(last)
    }

    /// "example.com", to say where a recipe is from.
    public static func site(of url: URL) -> String {
        let host = url.host ?? ""
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
