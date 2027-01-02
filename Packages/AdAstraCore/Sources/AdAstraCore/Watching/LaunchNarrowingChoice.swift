import Foundation

public enum YearOption: Sendable, Equatable, Hashable {
  case recent
  case allYears
  case year(Int)
}

public struct LaunchChoice: Sendable, Equatable {
  public var rocket: Rocket?
  public var site: LandingSite?
  public var year: YearOption?

  public init(rocket: Rocket? = nil, site: LandingSite? = nil, year: YearOption? = nil) {
    self.rocket = rocket
    self.site = site
    self.year = year
  }

  public var isNarrowing: Bool { rocket != nil || site != nil }
}

public struct LaunchPage: Sendable, Equatable {
  public let videos: [Video]
  public let count: Int
  public let countsLaunches: Bool
  public let rockets: [Rocket]
  public let sites: [LandingSite]
  public let years: [Int]
  public let offersRecent: Bool
  public let showsYearMenu: Bool
  public let choice: LaunchChoice
  public let window: YearOption
  /// What the page shows until the viewer chooses: Recent in Browse Videos, every year where launches are compared.
  public let restWindow: YearOption
  public let groupsByYear: Bool
  /// The kinds of landing the Land Together page can show; empty for every other page.
  public let kinds: [LandingKind]
  /// The kind in use, or nil when the page is not Land Together's.
  public let kind: LandingKind?
  let videoLine: String?

  /// Boosters are at rest, so the menu shows a check only for another kind.
  public var restKind: LandingKind? { kinds.first }

  /// Shown only while both kinds have a launch.
  public var showsKindMenu: Bool { kinds.count > 1 }

  /// Browse Videos' line beside the title: `countLabel`, or the livestreams the page shows.
  public var countLine: String { videoLine ?? countLabel }

  public var countLabel: String {
    if kind != nil { return "\(count) landing\(count == 1 ? "" : "s")" }
    return "\(count) launch\(count == 1 ? "" : "es")"
  }
}
