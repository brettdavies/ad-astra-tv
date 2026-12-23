import Foundation

/// Which address a try opens. The captioned one comes first until it fails to start or the redirect check closes it.
/// An address the redirect check closed is never opened again.
public struct StreamAddress: Sendable, Equatable {
  public private(set) var usesPlain = false
  private var closed: Set<URL> = []

  public init() {}

  public mutating func failed(on video: Video, beforeStart: Bool, closedByRedirect: Bool) {
    if closedByRedirect, let url = candidate(for: video) { closed.insert(url) }
    if beforeStart || closedByRedirect { usesPlain = true }
  }

  public func url(for video: Video) -> URL? {
    candidate(for: video).flatMap { closed.contains($0) ? nil : $0 }
  }

  public func isClosed(for video: Video) -> Bool {
    candidate(for: video).map(closed.contains) ?? false
  }

  private func candidate(for video: Video) -> URL? {
    usesPlain ? video.streamURL : video.playbackURLs.first
  }
}
