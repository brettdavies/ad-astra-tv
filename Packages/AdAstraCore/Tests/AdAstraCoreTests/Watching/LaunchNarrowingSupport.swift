@testable import AdAstraCore
import Foundation

enum NarrowingBuilder {
  static let stream = URL(string: "https://example.com/a.m3u8")!
  static let now = ManifestBuilder.date("2026-12-23T18:00:00Z")

  static func calendar(_ zone: String = "America/Chicago") -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US")
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
  }

  static func broadcast(_ id: String, _ date: String, launch: String? = nil, state: BroadcastState = .ended) -> Video {
    Video(
      id: id, kind: .broadcast, title: id, description: "", date: ManifestBuilder.date(date), state: state,
      streamURL: stream, launchID: launch
    )
  }

  static func posted(_ id: String, _ date: String, launch: String? = nil) -> Video {
    Video(
      id: id, kind: .postedVideo, title: id, description: "", date: ManifestBuilder.date(date), streamURL: stream,
      launchID: launch
    )
  }

  static func launch(_ id: String, _ rocket: Rocket? = nil, _ site: LandingSite? = nil) -> LaunchEntry {
    LaunchEntry(id: id, title: id, rocket: rocket, landingSite: site)
  }

  static func catalog(_ videos: [Video], _ launches: [LaunchEntry] = [], at time: Date = now) -> Catalog {
    Catalog(generatedAt: time.addingTimeInterval(-60), refreshSeconds: 60, videos: videos, launches: launches)
  }

  static func page(
    _ catalog: Catalog, filters: VideoFilters = VideoFilters(), _ choice: LaunchChoice = LaunchChoice(),
    at time: Date = now, zone: String = "America/Chicago"
  ) -> LaunchPage {
    LaunchNarrowing.page(in: catalog, filters: filters, choice: choice, now: time, calendar: calendar(zone))
  }

  static func ids(_ page: LaunchPage) -> [String] { page.videos.map(\.id) }

  static let fleetLaunches = [
    launch("L-f1", .falcon9, .droneShip), launch("L-f2", .falcon9, .land), launch("L-f3", .falcon9),
    launch("L-h1", .falconHeavy, .land), launch("L-s1", .starship, .tower), launch("L-s2", .starship),
    launch("L-old", .falcon9, .droneShip), launch("L-n1"),
  ]

  static let fleetVideos = [
    posted("film", "2026-12-22T18:00:00Z", launch: "L-f1"),
    broadcast("s1", "2026-12-21T18:00:00Z", launch: "L-s1"),
    broadcast("f1", "2026-12-20T18:00:00Z", launch: "L-f1"),
    broadcast("n1", "2026-12-15T18:00:00Z", launch: "L-n1"),
    broadcast("nolaunch", "2026-12-12T18:00:00Z"),
    broadcast("f2", "2026-12-10T18:00:00Z", launch: "L-f2"),
    broadcast("f3", "2026-11-20T18:00:00Z", launch: "L-f3"),
    broadcast("h1", "2026-06-01T18:00:00Z", launch: "L-h1"),
    broadcast("s2", "2025-07-10T18:00:00Z", launch: "L-s2"),
    broadcast("old", "2024-05-05T18:00:00Z", launch: "L-old"),
  ]

  static func fleet(
    without removed: Set<String> = [], adding extra: [Video] = [], launches more: [LaunchEntry] = []
  ) -> Catalog {
    catalog(fleetVideos.filter { !removed.contains($0.id) } + extra, fleetLaunches + more)
  }
}
