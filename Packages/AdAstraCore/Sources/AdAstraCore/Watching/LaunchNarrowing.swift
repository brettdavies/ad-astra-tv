import Foundation

public enum LaunchNarrowing {
  public static func page(
    in catalog: Catalog, choice: LaunchChoice, now: Date, calendar: Calendar
  ) -> LaunchPage {
    page(
      of: Source(
        videos: VideoList.videos(in: catalog, now: now), launches: catalog.launches, isTogether: false
      ),
      choice: choice, now: now, calendar: calendar
    )
  }

  /// The page of Launch Together, or of Land Together for a kind. A kind no launch has gives way to the first one
  /// that has, so boosters at rest become ships when only ships can land.
  public static func togetherPage(
    in catalog: Catalog, choice: LaunchChoice, mode: TogetherMode = .launch, now: Date, calendar: Calendar
  ) -> LaunchPage {
    let kinds = mode.landingKind == nil ? [] : TogetherLibrary.kinds(in: catalog)
    let kind = mode.landingKind.map { kinds.contains($0) ? $0 : kinds.first ?? $0 }
    let offered = TogetherLibrary.videos(in: catalog, mode: kind.map(TogetherMode.land) ?? .launch)
    return page(
      of: Source(
        videos: offered, launches: catalog.launches, isTogether: true, kinds: kinds, kind: kind
      ),
      choice: choice, now: now, calendar: calendar
    )
  }

  private struct Source {
    let videos: [Video]
    let launches: [LaunchEntry]
    let isTogether: Bool
    var kinds: [LandingKind] = []
    var kind: LandingKind?

    /// Every ship is a Starship and the landing sites are the boosters', so Ship Landings has no rocket or site menu
    /// and, like a narrowed page, shows every year at rest.
    var isShips: Bool { kind == .ship }
  }

  private static func page(of source: Source, choice: LaunchChoice, now: Date, calendar: Calendar) -> LaunchPage {
    let lookup = Lookup(source.launches)
    let launched = source.videos.compactMap { video in
      lookup.launch(of: video).map { (video, $0) }
    }
    let rockets = source.isShips ? [] : Set(launched.compactMap(\.1.rocket))
    let rocket = choice.rocket.flatMap { rockets.contains($0) ? $0 : nil }
    let sites =
      source.isShips ? [] : Set(launched.filter { rocket == nil || $0.1.rocket == rocket }.compactMap(\.1.landingSite))
    let site = choice.site.flatMap { sites.contains($0) ? $0 : nil }
    let narrowing = LaunchChoice(rocket: rocket, site: site)
    let fits = { (video: Video) in lookup.launch(of: video).map { fits($0, narrowing) } ?? false }

    let narrows = narrowing.isNarrowing || source.isShips
    let base = narrows ? source.videos.filter { $0.isLive || fits($0) } : source.videos
    let year = { (video: Video) in calendar.component(.year, from: video.date) }
    let years = Set(base.filter { !$0.isLive }.map(year)).sorted(by: >)
    let recentStart = Self.recentStart(now: now, calendar: calendar)
    let inRecent = base.filter { $0.isLive || $0.date >= recentStart }
    let offersRecent = !narrows && (years.isEmpty || inRecent.contains { !$0.isLive })

    let rest: YearOption = offersRecent && !source.isTogether ? .recent : .allYears
    let chosen = kept(choice.year, rest: rest, offersRecent: offersRecent, years: years)
    let window = chosen ?? rest
    let videos: [Video] =
      switch window {
      case .recent: inRecent
      case .allYears: base
      case let .year(wanted): base.filter { $0.isLive || year($0) == wanted }
      }
    let countsLaunches = source.isTogether || narrows
    let launches = Set(videos.compactMap { countsLaunches && fits($0) ? $0.launchID : nil })
    let count = countsLaunches ? launches.count : videos.count
    let catalogYears = Set(source.videos.filter { !$0.isLive }.map(year))
    let showsYearMenu = catalogYears.count > 1
    let videoLine = countsLaunches
      ? nil : VideoCountLine.make(count: videos.count, isRecent: showsYearMenu && window == .recent)
    return LaunchPage(
      videos: videos, count: count, countsLaunches: countsLaunches,
      rockets: Rocket.allCases.filter(rockets.contains), sites: LandingSite.allCases.filter(sites.contains),
      years: years, offersRecent: offersRecent, showsYearMenu: showsYearMenu,
      choice: LaunchChoice(rocket: rocket, site: site, year: chosen), window: window, restWindow: rest,
      groupsByYear: narrows && window == .allYears && launches.count <= groupByYearLimit, kinds: source.kinds,
      kind: source.kind, videoLine: videoLine
    )
  }

  private static let groupByYearLimit = 100

  /// The current year and the last 90 days both run up to now, so the one holding more videos is the one that starts earlier.
  static func recentStart(now: Date, calendar: Calendar) -> Date {
    let yearStart = calendar.dateInterval(of: .year, for: now)?.start ?? now
    let daysAgo = calendar.date(byAdding: .day, value: -90, to: now) ?? now
    return min(yearStart, calendar.startOfDay(for: daysAgo))
  }

  private static func kept(_ year: YearOption?, rest: YearOption, offersRecent: Bool, years: [Int]) -> YearOption? {
    if year == rest { return nil }
    return switch year {
    case .none: nil
    case .recent: offersRecent ? .recent : nil
    case .allYears: .allYears
    case let .year(wanted): years.contains(wanted) ? .year(wanted) : nil
    }
  }

  private static func fits(_ launch: LaunchEntry, _ narrowing: LaunchChoice) -> Bool {
    (narrowing.rocket == nil || launch.rocket == narrowing.rocket)
      && (narrowing.site == nil || launch.landingSite == narrowing.site)
  }

  struct Lookup {
    private let launches: [String: LaunchEntry]

    init(_ list: [LaunchEntry]) {
      launches = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func launch(of video: Video) -> LaunchEntry? { video.launchID.flatMap { launches[$0] } }
  }
}
