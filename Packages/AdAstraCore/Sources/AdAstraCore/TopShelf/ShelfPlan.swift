import Foundation

public struct ShelfItem: Sendable, Equatable {
  public let identifier: String
  public let contextTitle: String
  public let title: String
  public let imageURL: URL?
  public let expiration: Date?
  public let playLink: URL?
  public let moreInfoLink: URL
}

public enum ShelfPlan {
  /// The app's own copy is `DeepLink.scheme`; a test holds the two equal.
  public static let linkScheme = "adastratv"
  public static let videosWithALaunch = 2
  public static let videosWithoutALaunch = 3

  /// `clockOffset` is the server's time minus the device's: system code compares expiry with the device's clock.
  public static func items(
    in catalog: Catalog, now: Date, calendar: Calendar, clockOffset: Double = 0
  ) -> [ShelfItem] {
    let live = OpeningRules.liveVideos(in: catalog, now: now)
    if !live.isEmpty {
      let expiry = catalog.generatedAt.addingTimeInterval(VideoList.liveEntryLifetime - clockOffset)
      return live.compactMap { item(for: $0, prefix: "live", context: "Live Now", expiration: expiry) }
    }
    let launch = launchItem(in: catalog, now: now, calendar: calendar, clockOffset: clockOffset)
    let count = launch == nil ? videosWithoutALaunch : videosWithALaunch
    let recent = VideoList.videos(in: catalog, filters: VideoFilters(), now: now).prefix(count).compactMap {
      item(for: $0, prefix: "video", context: LaunchDateText.day($0.date, calendar: calendar), expiration: nil)
    }
    return [launch].compactMap(\.self) + recent
  }

  private static func item(
    for video: Video, prefix: String, context: String, expiration: Date?
  ) -> ShelfItem? {
    guard let more = link("video", video.id), let play = link("play", video.id) else { return nil }
    return ShelfItem(
      identifier: "\(prefix)-\(video.id)", contextTitle: context, title: video.title,
      imageURL: video.images.wide, expiration: expiration, playLink: play, moreInfoLink: more
    )
  }

  private static func launchItem(
    in catalog: Catalog, now: Date, calendar: Calendar, clockOffset: Double
  ) -> ShelfItem? {
    var next = NextLaunch()
    next.update(catalog: catalog, file: nil, now: now, calendar: calendar)
    guard let id = next.launchID, let entry = catalog.launches.first(where: { $0.id == id }),
          let planned = entry.plannedLiftoffAt, let more = link("countdown", id)
    else { return nil }
    let isDay = entry.plannedPrecision == .day
    let day = LaunchDateText.day(planned, calendar: calendar)
    let when = isDay ? day : "\(day), \(LaunchDateText.time(planned, calendar: calendar))"
    let end = isDay ? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: planned)) : planned
    let broadcast = catalog.videos.filter { $0.launchID == id }.max { $0.date < $1.date }
    return ShelfItem(
      identifier: "launch-\(id)", contextTitle: "Next Launch, \(when)", title: entry.title,
      imageURL: broadcast?.images.wide, expiration: (end ?? planned).addingTimeInterval(-clockOffset),
      playLink: nil, moreInfoLink: more
    )
  }

  private static func link(_ host: String, _ id: String) -> URL? {
    var parts = URLComponents()
    parts.scheme = linkScheme
    parts.host = host
    parts.path = "/" + id
    return parts.url
  }
}
