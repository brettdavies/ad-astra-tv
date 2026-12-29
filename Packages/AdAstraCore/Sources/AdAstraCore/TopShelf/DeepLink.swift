import Foundation

/// The addresses that open the app at something, both ways round. Cards already on a Home Screen keep theirs, so a form
/// that has been written has to stay readable.
public enum DeepLink: Sendable, Equatable {
  case open
  case play(String)
  case video(String)
  case countdown(String)
  case together(String, String)

  private enum Host: String {
    case open, play, video, countdown, together
  }

  private static let scheme = "adastratv"

  /// An identifier is only ever looked up, never used as an address.
  public init?(url: URL) {
    guard url.scheme?.lowercased() == Self.scheme else { return nil }
    let ids = url.pathComponents.filter { $0 != "/" }
    guard url.user == nil, url.password == nil, url.port == nil,
          let host = url.host(percentEncoded: false)?.lowercased(), ids.allSatisfy(CatalogDecoder.isValidID)
    else {
      self = .open
      return
    }
    switch (Host(rawValue: host), ids.count) {
    case (.play, 1): self = .play(ids[0])
    case (.video, 1): self = .video(ids[0])
    case (.countdown, 1): self = .countdown(ids[0])
    case (.together, 2): self = .together(ids[0], ids[1])
    default: self = .open
    }
  }

  public var url: URL? {
    let (host, ids): (Host, [String]) = switch self {
    case .open: (.open, [])
    case let .play(id): (.play, [id])
    case let .video(id): (.video, [id])
    case let .countdown(id): (.countdown, [id])
    case let .together(first, second): (.together, [first, second])
    }
    var parts = URLComponents()
    parts.scheme = Self.scheme
    parts.host = host.rawValue
    parts.path = ids.map { "/" + $0 }.joined()
    return parts.url
  }
}
