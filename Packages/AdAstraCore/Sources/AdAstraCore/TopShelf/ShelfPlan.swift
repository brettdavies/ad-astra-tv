import Foundation

public struct ShelfItem: Sendable, Equatable {
  public let identifier: String
  public let contextTitle: String
  public let title: String
  public let imageURL: URL?
  public let expiration: Date?
  public let playLink: URL?
  public let moreInfoLink: URL

  /// What the system draws, so two shelves compare equal when only their expiry times moved.
  public var withoutExpiry: ShelfItem {
    ShelfItem(
      identifier: identifier, contextTitle: contextTitle, title: title, imageURL: imageURL, expiration: nil,
      playLink: playLink, moreInfoLink: moreInfoLink
    )
  }
}

public enum ShelfPlan {
  /// The app's own copy is `DeepLink.scheme`; a test holds the two equal.
  public static let linkScheme = "adastratv"
  public static let itemLimit = 5
  public static let titleLimit = 80
  public static let launchHorizon: Double = 365 * 86400

  /// Live broadcasts, then the next launch, then the most recent launches' broadcasts, and recordings of other kinds
  /// only when those run short. `clockOffset` is the server's time minus the device's: system code compares expiry with
  /// the device's clock.
  public static func items(
    in catalog: Catalog, now: Date, calendar: Calendar, clockOffset: Double = 0
  ) -> [ShelfItem] {
    let live = liveVideos(in: catalog, now: now)
    let expiry = catalog.generatedAt.addingTimeInterval(VideoList.liveEntryLifetime - clockOffset)
    var items = live.compactMap { item(for: $0, prefix: "live", context: "Live Now", expiration: expiry) }
    guard items.count < itemLimit else { return items }
    let launch = launchItem(
      in: catalog, now: now, calendar: calendar, clockOffset: clockOffset, skipping: Set(live.compactMap(\.launchID))
    )
    items += [launch?.item].compactMap(\.self)
    let recent = recentVideos(in: catalog, slots: itemLimit - items.count, skipping: launch?.id)
    return items + recent.compactMap {
      item(for: $0, prefix: "video", context: LaunchDateText.day($0.date, calendar: calendar), expiration: nil)
    }
  }

  /// A finished video that plays, by the same rule as `VideoList`.
  static func isRecording(_ video: Video) -> Bool {
    switch video.state {
    case .live, .upcoming: false
    case .ended: video.streamURL != nil
    case nil: true
    }
  }

  private static func liveVideos(in catalog: Catalog, now: Date) -> [Video] {
    guard StampFreshness.isFresh(catalog.generatedAt, within: VideoList.liveEntryLifetime, now: now) else { return [] }
    var newest = NewestVideos(limit: itemLimit)
    for video in catalog.videos where video.isLive { newest.offer(video) }
    return newest.videos
  }

  private static func recentVideos(in catalog: Catalog, slots: Int, skipping launchID: String?) -> [Video] {
    guard slots > 0 else { return [] }
    var launches = NewestVideos(limit: slots)
    var others = NewestVideos(limit: slots)
    for video in catalog.videos where isRecording(video) {
      if let launchID, video.launchID == launchID { continue }
      if video.kind == .broadcast, video.launchID != nil { launches.offer(video) } else { others.offer(video) }
    }
    return launches.videos + others.videos.prefix(slots - launches.videos.count)
  }

  private static func item(for video: Video, prefix: String, context: String, expiration: Date?) -> ShelfItem? {
    guard let more = link("video", video.id), let play = link("play", video.id) else { return nil }
    return ShelfItem(
      identifier: "\(prefix)-\(video.id)", contextTitle: context, title: String(video.title.prefix(titleLimit)),
      imageURL: video.images.wide, expiration: expiration, playLink: play, moreInfoLink: more
    )
  }

  private static func launchItem(
    in catalog: Catalog, now: Date, calendar: Calendar, clockOffset: Double, skipping liveLaunches: Set<String>
  ) -> (id: String, item: ShelfItem)? {
    var narrowed = catalog
    narrowed.launches = catalog.launches.filter { entry in
      !liveLaunches.contains(entry.id) && (entry.plannedLiftoffAt?.timeIntervalSince(now) ?? 0) <= launchHorizon
    }
    var next = NextLaunch()
    next.update(catalog: narrowed, file: nil, now: now, calendar: calendar)
    guard let id = next.launchID, let entry = narrowed.launches.first(where: { $0.id == id }),
          let planned = entry.plannedLiftoffAt, let more = link("countdown", id)
    else { return nil }
    let isDay = entry.plannedPrecision == .day
    let day = LaunchDateText.day(planned, calendar: calendar)
    let when = isDay ? day : "\(day), \(LaunchDateText.time(planned, calendar: calendar))"
    let end = isDay ? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: planned)) : planned
    let broadcast = catalog.videos.filter { $0.launchID == id }.max { $0.date < $1.date }
    let item = ShelfItem(
      identifier: "launch-\(id)", contextTitle: "Next Launch, \(when)", title: String(entry.title.prefix(titleLimit)),
      imageURL: broadcast?.images.wide, expiration: (end ?? planned).addingTimeInterval(-clockOffset),
      playLink: nil, moreInfoLink: more
    )
    return (id, item)
  }

  private static func link(_ host: String, _ id: String) -> URL? {
    var parts = URLComponents()
    parts.scheme = linkScheme
    parts.host = host
    parts.path = "/" + id
    return parts.url
  }
}

/// The newest few videos of a stream of them, kept in `VideoList`'s order without sorting the whole library.
private struct NewestVideos {
  let limit: Int
  private(set) var videos: [Video] = []

  mutating func offer(_ video: Video) {
    let index = videos.firstIndex { Self.isNewer(video, than: $0) } ?? videos.count
    guard index < limit else { return }
    videos.insert(video, at: index)
    if videos.count > limit { videos.removeLast() }
  }

  private static func isNewer(_ lhs: Video, than rhs: Video) -> Bool {
    lhs.date != rhs.date ? lhs.date > rhs.date : lhs.id < rhs.id
  }
}
