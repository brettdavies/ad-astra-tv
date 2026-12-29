import Foundation

public enum ShelfPlan {
  public static let linkScheme = "adastratv"
  /// Cards in all, Launch Together included.
  public static let itemLimit = 6
  public static let titleLimit = 80
  public static let togetherNameLimit = 40
  public static let launchHorizon: Double = 365 * 86400

  static let sharedLimit = itemLimit - 1
  static let liveTitle = "Live Now"
  static let nextTitle = "Next Launch"
  static let togetherTitle = "Launch Together"
  static let recentLaunchesTitle = "Recent Launches"
  static let recentVideosTitle = "Recent Videos"

  /// Live broadcasts, then the next launch, then Launch Together, then the most recent launches' broadcasts, and
  /// recordings of other kinds only when those run short. Live, next and recent cards share `sharedLimit` places; the
  /// one place kept for Launch Together stays empty without a pair. `clockOffset` is the server's time minus the
  /// device's: system code compares expiry with the device's clock.
  public static func items(
    in catalog: Catalog, now: Date, calendar: Calendar, clockOffset: Double = 0
  ) -> [ShelfItem] {
    let live = liveVideos(in: catalog, now: now)
    let pictures = ShelfPictures(addresses: catalog.shelf, now: now, calendar: calendar)
    let expiry = catalog.generatedAt.addingTimeInterval(VideoList.liveEntryLifetime - clockOffset)
    let liveItems = live.compactMap { video in
      let identifier = "live-\(video.id)"
      return item(
        for: video, identifier: identifier, section: liveTitle, context: liveTitle,
        pictures: pictures.find(identifier),
        firstLine: catalog.launches.first { $0.id == video.launchID }.flatMap {
          plannedLine(for: $0, now: now, calendar: calendar)
        },
        expiration: expiry
      )
    }
    let launch = liveItems.count < sharedLimit
      ? launchItem(
        in: catalog, pictures: pictures, clockOffset: clockOffset, skipping: Set(live.compactMap(\.launchID))
      ) : nil
    let slots = sharedLimit - liveItems.count - (launch == nil ? 0 : 1)
    let recent = recentVideos(in: catalog, slots: slots, skipping: launch?.id)
    let together = TogetherPair.newest(in: catalog).flatMap { togetherItem($0, in: catalog, pictures: pictures) }
    return liveItems + [launch?.item, together].compactMap(\.self)
      + recent.launches.compactMap { recentItem($0, section: recentLaunchesTitle, pictures: pictures) }
      + recent.others.compactMap { recentItem($0, section: recentVideosTitle, pictures: pictures) }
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
    var newest = NewestVideos(limit: sharedLimit)
    for video in catalog.videos where video.isLive { newest.offer(video) }
    return newest.videos
  }

  private static func recentVideos(
    in catalog: Catalog, slots: Int, skipping launchID: String?
  ) -> (launches: [Video], others: [Video]) {
    guard slots > 0 else { return ([], []) }
    var launches = NewestVideos(limit: slots)
    var others = NewestVideos(limit: slots)
    for video in catalog.videos where isRecording(video) {
      if let launchID, video.launchID == launchID { continue }
      if video.kind == .broadcast, video.launchID != nil { launches.offer(video) } else { others.offer(video) }
    }
    return (launches.videos, Array(others.videos.prefix(slots - launches.videos.count)))
  }

  private static func recentItem(_ video: Video, section: String, pictures: ShelfPictures) -> ShelfItem? {
    let identifier = "video-\(video.id)"
    let day = GalleryRules.day(of: video, now: pictures.now, calendar: pictures.calendar)
    return item(
      for: video, identifier: identifier, section: section, context: day,
      pictures: pictures.find(identifier, on: .recorded(video.date))
    )
  }

  private static func item(
    for video: Video, identifier: String, section: String, context: String,
    pictures: ShelfPictures.Found, firstLine: String? = nil, expiration: Date? = nil
  ) -> ShelfItem? {
    guard let more = link("video", video.id), let play = link("play", video.id) else { return nil }
    let title = String(video.title.prefix(titleLimit))
    return ShelfItem(
      identifier: identifier, section: section, contextTitle: context, title: title,
      label: video.isLive ? "\(context), \(title)" : "\(title), \(context)",
      fullImageURL: pictures.full ?? video.images.wide, cardImageURL: pictures.card ?? video.images.wide, expiration: expiration,
      playLink: play, moreInfoLink: more, summary: summary([firstLine, about(video)]), creationDate: video.date,
      duration: isRecording(video) ? length(of: video) : nil, opensPage: video.isFinishedBroadcast
    )
  }

  private static func about(_ video: Video) -> String {
    video.description.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func summary(_ lines: [String?]) -> String? {
    let text = lines.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "\n")
    return text.isEmpty ? nil : text
  }

  /// Never "today": the system decides when the shelf is drawn again.
  private static func plannedLine(for launch: LaunchEntry, now: Date, calendar: Calendar) -> String? {
    guard launch.plannedPrecision == .minute, let planned = launch.plannedLiftoffAt, planned > now else { return nil }
    let day = LaunchDateText.day(planned, calendar: calendar)
    return "Planned for \(day) at \(LaunchDateText.time(planned, calendar: calendar))"
  }

  private static func length(of video: Video) -> Double? {
    video.durationSeconds.flatMap { $0 > 0 ? Double($0) : nil }
  }

  private static func togetherItem(_ pair: TogetherPair, in catalog: Catalog, pictures: ShelfPictures) -> ShelfItem? {
    guard let link = link("together", pair.first.id, pair.second.id) else { return nil }
    let names = [pair.firstLaunch, pair.secondLaunch].map { String(($0.shortTitle ?? $0.title).prefix(togetherNameLimit)) }
    let title = names.joined(separator: " and ")
    let dated = zip(names, [pair.first, pair.second]).map { name, video in
      "\(name) from \(GalleryRules.caption(for: video, now: pictures.now, calendar: pictures.calendar))"
    }.joined(separator: " and ")
    let opening = pair.isMostRecent(in: catalog) ? "The two most recent launches" : "Two recent launches"
    let identifier = "together-\(pair.first.id)-\(pair.second.id)"
    let still = pair.second.images.wide
    let found = pictures.find(identifier)
    return ShelfItem(
      identifier: identifier, section: togetherTitle, contextTitle: togetherTitle, title: title,
      label: "\(togetherTitle), \(title)", fullImageURL: found.full ?? still,
      cardImageURL: found.card ?? still, expiration: nil, playLink: link, moreInfoLink: link,
      summary: "\(opening), \(dated).", creationDate: nil, duration: nil
    )
  }

  private static func launchItem(
    in catalog: Catalog, pictures: ShelfPictures, clockOffset: Double, skipping liveLaunches: Set<String>
  ) -> (id: String, item: ShelfItem)? {
    let (now, calendar) = (pictures.now, pictures.calendar)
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
    let heading = "\(nextTitle), \(when)"
    let identifier = "launch-\(id)"
    let title = String(entry.title.prefix(titleLimit))
    let clip = countsDown(next.state(now: now, calendar: calendar), in: catalog, now: now) ? entry.countdownClipURL : nil
    let found = pictures.find(identifier, on: .planned(planned))
    let picture = LaunchPicture.video(for: id, in: catalog)
    let borrowed = picture.flatMap { LaunchPicture.line(for: $0, launchID: id, now: now, calendar: calendar) }
    let plannedLine = clip == nil ? plannedLine(for: entry, now: now, calendar: calendar) : nil
    var item = ShelfItem(
      identifier: identifier, section: heading, contextTitle: clip == nil ? heading : nextTitle, title: title,
      label: "\(nextTitle), \(title), \(when)", fullImageURL: found.full ?? picture?.images.wideOrSmall,
      cardImageURL: found.card ?? (borrowed == nil ? picture?.images.wideOrSmall : nil),
      expiration: (end ?? planned).addingTimeInterval(-clockOffset), playLink: nil, moreInfoLink: more,
      summary: summary([plannedLine, broadcast.map(about), found.full == nil ? borrowed : nil]), creationDate: planned,
      duration: nil
    )
    item.clipURL = clip
    item.clipTitle = clip == nil ? nil : when
    return (id, item)
  }

  /// Close to liftoff the app's clock needs the launch's own file, which the shelf doesn't read; the clip's server does.
  private static func countsDown(_ state: NextLaunch.State, in catalog: Catalog, now: Date) -> Bool {
    let isListFresh = StampFreshness.isFresh(catalog.generatedAt, within: NextLaunch.manifestLifetime, now: now)
    return switch state {
    case .ticking, .comingUp: true
    case .days: isListFresh
    case let .clockOld(planned): isListFresh && planned.timeIntervalSince(now) <= LaunchFile.countdownWindow
    default: false
    }
  }

  private static func link(_ host: String, _ ids: String...) -> URL? {
    var parts = URLComponents()
    parts.scheme = linkScheme
    parts.host = host
    parts.path = ids.map { "/" + $0 }.joined()
    return parts.url
  }
}
