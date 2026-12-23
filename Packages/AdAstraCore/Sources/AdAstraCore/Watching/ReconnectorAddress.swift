import Foundation

/// Which address a try opens. The captioned one comes first until it fails to start or the redirect check closes it.
public struct StreamAddress: Sendable, Equatable {
  public private(set) var usesPlain = false

  public init() {}

  public mutating func failed(beforeStart: Bool, closedByRedirect: Bool) {
    if beforeStart || closedByRedirect { usesPlain = true }
  }

  public func url(for video: Video) -> URL? {
    if usesPlain { return video.streamURL ?? video.captionedStreamURL }
    return video.playbackURLs.first
  }
}
