import Foundation

public struct VideoFilters: Sendable, Hashable {
  public var showsBroadcasts: Bool
  public var showsVideos: Bool

  public init(showsBroadcasts: Bool = true, showsVideos: Bool = true) {
    self.showsBroadcasts = showsBroadcasts
    self.showsVideos = showsVideos
  }

  /// What a new install shows. `Preferences` falls back to this when the viewer has stored no choice.
  public static let firstChoice = VideoFilters(showsBroadcasts: true, showsVideos: false)

  /// What the menu on Browse Videos offers, in this order.
  public static let choices = [
    firstChoice, VideoFilters(), VideoFilters(showsBroadcasts: false, showsVideos: true),
  ]

  /// No choice turns everything off, so a pair with both off reads as Broadcasts.
  public var normalized: VideoFilters { showsBroadcasts || showsVideos ? self : .firstChoice }

  public var title: String {
    switch (normalized.showsBroadcasts, normalized.showsVideos) {
    case (true, true): "Livestreams and Clips"
    case (false, true): "Clips"
    default: "Livestreams"
    }
  }
}

public enum VideoList {
  public static let liveEntryLifetime: Double = 600

  public static func videos(in catalog: Catalog, filters: VideoFilters, now: Date) -> [Video] {
    let trustsLive = trustsLive(in: catalog, now: now)
    let shown = catalog.videos.filter { video in
      if video.isLive { return trustsLive }
      return isRecording(video) && (video.kind == .postedVideo ? filters.showsVideos : filters.showsBroadcasts)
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
