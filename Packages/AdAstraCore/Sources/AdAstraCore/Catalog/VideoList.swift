import Foundation

public enum VideoList {
  public static let liveEntryLifetime: Double = 600

  public static func videos(in catalog: Catalog, now: Date) -> [Video] {
    let trustsLive = trustsLive(in: catalog, now: now)
    let shown = catalog.videos.filter { video in
      if video.isLive { return trustsLive }
      return isRecording(video)
    }
    return shown.sorted { lhs, rhs in
      lhs.isLive != rhs.isLive ? lhs.isLive : NewestVideos.isNewer(lhs, than: rhs)
    }
  }

  static func trustsLive(in catalog: Catalog, now: Date) -> Bool {
    StampFreshness.isFresh(catalog.generatedAt, within: liveEntryLifetime, now: now)
  }

  /// A finished video that plays.
  static func isRecording(_ video: Video) -> Bool {
    switch video.state {
    case .live, .upcoming: false
    case .ended: video.streamURL != nil
    case nil: true
    }
  }
}
