@testable import AdAstraCore
import Foundation

enum TogetherBuilder {
  static let address = URL(string: "https://example.com/launch.json")!

  static func launch(
    _ id: String, _ rocket: Rocket? = nil, _ site: LandingSite? = nil, url: URL? = address, planned: Date? = nil,
    signed: Bool = true
  ) -> LaunchEntry {
    LaunchEntry(
      id: id, title: id, url: url, plannedLiftoffAt: planned, rocket: rocket, landingSite: site,
      isLiftoffSignedOff: signed
    )
  }

  static func video(
    _ id: String, _ date: String = "2026-12-20T18:00:00Z", launch: String? = nil, kind: VideoKind = .broadcast,
    state: BroadcastState? = .ended, stream: Bool = true, short: String? = nil
  ) -> Video {
    Video(
      id: id, kind: kind, title: "Title \(id)", shortTitle: short, description: "", date: ManifestBuilder.date(date),
      state: kind == .postedVideo ? nil : state, streamURL: stream ? NarrowingBuilder.stream : nil, launchID: launch
    )
  }

  static let fleetLaunches = NarrowingBuilder.fleetLaunches.map { entry in
    var flown = entry
    flown.url = address
    flown.isLiftoffSignedOff = true
    return flown
  }

  static var fleet: Catalog { NarrowingBuilder.catalog(NarrowingBuilder.fleetVideos, fleetLaunches) }

  /// One broadcast for each rocket, the first a day newer than the second, and so on.
  static func ranked(_ rockets: [Rocket?]) -> Catalog {
    let launches = rockets.enumerated().map { launch("l\($0.offset)", $0.element) }
    let videos = rockets.indices.map { video("v\($0)", "2026-12-\(20 - $0)T18:00:00Z", launch: "l\($0)") }
    return NarrowingBuilder.catalog(videos, launches)
  }

  static func falconFleet(_ count: Int) -> Catalog {
    let base = ManifestBuilder.date("2026-12-20T18:00:00Z")
    let launches = (0 ..< count).map { launch("l\($0)", .falcon9) }
    let videos = (0 ..< count).map { index in
      var made = video("v\(index)", launch: "l\(index)")
      made.date = base.addingTimeInterval(-86400 * Double(index))
      return made
    }
    return NarrowingBuilder.catalog(videos, launches)
  }

  static func page(
    _ catalog: Catalog, _ choice: LaunchChoice = LaunchChoice(), at time: Date = NarrowingBuilder.now
  ) -> LaunchPage {
    LaunchNarrowing.togetherPage(in: catalog, choice: choice, now: time, calendar: NarrowingBuilder.calendar())
  }

  static func ids(_ videos: [Video]) -> [String] { videos.map(\.id) }
}
