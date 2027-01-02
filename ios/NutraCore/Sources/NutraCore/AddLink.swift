import Foundation

/// The links that open an add screen, from the widgets and from Siri. They only open it: any app or web page can send
/// one, so a link carries no food or amount, and anything beyond the plain address is refused.
public enum AddLink: String, CaseIterable, Sendable {
  case food, barcode, photo, menu

  public var url: URL { URL(string: "nutravision://add/\(rawValue)")! }

  public init?(_ url: URL) {
    guard let link = Self.allCases.first(where: { $0.url.absoluteString == url.absoluteString }) else { return nil }
    self = link
  }
}
