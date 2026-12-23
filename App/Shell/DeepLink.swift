import Foundation

enum DeepLink: Equatable {
  case open
  case play(String)
  case video(String)
  case countdown(String)

  static let scheme = "adastratv"
  static let maxIdentifierLength = 128

  /// Nil for another scheme. Anything else that is not a known form is `open`; an identifier is only ever looked up.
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
    default: self = .open
    }
  }

  private static func identifier(_ text: String) -> String? {
    let allowed = text.utf8.allSatisfy { byte in
      (byte >= 97 && byte <= 122) || (byte >= 65 && byte <= 90) || (byte >= 48 && byte <= 57)
        || byte == 45 || byte == 46 || byte == 95
    }
    return allowed && !text.isEmpty && text.utf8.count <= maxIdentifierLength ? text : nil
  }
}
