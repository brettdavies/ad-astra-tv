@testable import AdAstraCore
import Foundation

enum LandingBuilder {
  typealias Build = TogetherBuilder

  static func launch(
    _ id: String, _ rocket: Rocket?, _ site: LandingSite? = nil, landings: [String] = []
  ) -> LaunchEntry {
    var entry = Build.launch(id, rocket, site)
    entry.landings = landings
    return entry
  }

  /// Newest first: two boosters of this year, a Starship with both kinds, a launch with no field, a Starship with
  /// a ship only, and a booster from 2024.
  static let launches = [
    launch("b1", .falcon9, .droneShip, landings: ["Booster Landing"]),
    launch("s1", .starship, .tower, landings: ["Booster Catch", "Ship Catch"]),
    launch("bare", .falcon9, .land),
    launch("b2", .falconHeavy, .land, landings: ["Booster Landing"]),
    launch("s2", .starship, nil, landings: ["Ship Splashdown"]),
    launch("old", .falcon9, .droneShip, landings: ["Booster Landing"]),
  ]

  static let videos = [
    Build.video("b1", "2026-12-20T18:00:00Z", launch: "b1"),
    Build.video("s1", "2026-12-15T18:00:00Z", launch: "s1"),
    Build.video("bare", "2026-12-12T18:00:00Z", launch: "bare"),
    Build.video("b2", "2026-11-10T18:00:00Z", launch: "b2"),
    Build.video("s2", "2025-07-10T18:00:00Z", launch: "s2"),
    Build.video("old", "2024-05-05T18:00:00Z", launch: "old"),
  ]

  static var catalog: Catalog { NarrowingBuilder.catalog(videos, launches) }

  /// The same flights with the landings of `kind` taken out of every launch.
  static func lacking(_ kind: LandingKind) -> Catalog {
    var made = catalog
    for index in made.launches.indices { made.launches[index].landings.removeAll(where: kind.owns) }
    return made
  }

  static func page(
    _ mode: TogetherMode, _ choice: LaunchChoice = LaunchChoice(), in catalog: Catalog = catalog
  ) -> LaunchPage {
    LaunchNarrowing.togetherPage(
      in: catalog, choice: choice, mode: mode, now: NarrowingBuilder.now, calendar: NarrowingBuilder.calendar()
    )
  }
}
