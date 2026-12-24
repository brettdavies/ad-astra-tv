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
  public let groupsByYear: Bool

  public var restWindow: YearOption { offersRecent ? .recent : .allYears }

  public var countLabel: String {
    let unit = countsLaunches ? "launch" : "video"
    return "\(count) \(unit)\(count == 1 ? "" : countsLaunches ? "es" : "s")"
  }
}
