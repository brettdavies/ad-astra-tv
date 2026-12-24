import AdAstraCore
import Foundation

enum DeepLink: Equatable {
  case open
  case play(String)
  case video(String)
  case countdown(String)
  case together(String, String)

  static let scheme = ShelfPlan.linkScheme

  /// An identifier is only ever looked up, never used as an address.
  init?(url: URL) {
    guard url.scheme?.lowercased() == Self.scheme else { return nil }
    guard url.user == nil, url.password == nil, url.port == nil,
          let host = url.host(percentEncoded: false)?.lowercased()
    else {
      self = .open
      return
    }
    let parts = url.pathComponents.filter { $0 != "/" }
    switch (host, parts.count) {
    case ("play", 1): self = Self.identifier(parts[0]).map(DeepLink.play) ?? .open
    case ("video", 1): self = Self.identifier(parts[0]).map(DeepLink.video) ?? .open
    case ("countdown", 1): self = Self.identifier(parts[0]).map(DeepLink.countdown) ?? .open
    case ("together", 2):
      if let first = Self.identifier(parts[0]), let second = Self.identifier(parts[1]) {
        self = .together(first, second)
      } else {
        self = .open
      }
    default: self = .open
    }
  }

  private static func identifier(_ text: String) -> String? {
    OpeningRules.isCatalogID(text) ? text : nil
  }
}
