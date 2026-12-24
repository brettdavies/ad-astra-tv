@testable import AdAstraCore
import Foundation

enum ShelfFixture {
  static let now = Fixture.date("2026-12-23T18:00:00Z")
  static let root = "https://data.example.org/v1/images"

  static func video(
    _ id: String, live: Bool = false, minutesAgo: Double = 60, kind: VideoKind = .broadcast,
    launch: String? = nil, state: BroadcastState? = nil, pictures: Bool = true, stream: Bool = true,
    title: String? = nil
  ) -> Video {
    let isPosted = kind == .postedVideo
    let broadcastState = isPosted ? nil : state ?? (live ? .live : .ended)
    return Video(
      id: id, kind: kind, title: title ?? "Title \(id)", description: "About \(id).",
      date: now.addingTimeInterval(-minutesAgo * 60), state: broadcastState,
      streamURL: broadcastState == .upcoming || !stream ? nil : URL(string: ManifestBuilder.broadcastStream),
      durationSeconds: live || broadcastState == .upcoming ? nil : 3600, launchID: launch,
      images: pictures ? VideoImages(wide: URL(string: "\(root)/\(id)-wide.jpg"), small: URL(string: "\(root)/\(id)-small.jpg")) : VideoImages()
    )
  }

  static func launch(_ id: String, at planned: String?, precision: PlannedPrecision = .minute) -> LaunchEntry {
    LaunchEntry(
      id: id, title: "Launch \(id)", plannedLiftoffAt: planned.map(Fixture.date),
      plannedPrecision: planned == nil ? nil : precision
    )
  }

  /// A launch that has flown: it has a file address and no planned liftoff.
  static func flown(
    _ id: String, title: String? = nil, short: String? = nil, address: Bool = true, signed: Bool = true
  ) -> LaunchEntry {
    LaunchEntry(
      id: id, title: title ?? "Launch \(id)", shortTitle: short,
      url: address ? URL(string: "https://data.example.org/v1/launches/\(id).json") : nil,
      isLiftoffSignedOff: signed
    )
  }

  /// `count` finished broadcasts of as many flown launches, the newest one a day old: `b1` of `p1`, `b2` of `p2`, and so on.
  static func past(_ count: Int) -> (videos: [Video], launches: [LaunchEntry]) {
    let ids = (0 ..< count).map { $0 + 1 }
    return (
      ids.map { video("b\($0)", minutesAgo: Double(1440 * $0), launch: "p\($0)") },
      ids.map { flown("p\($0)") }
    )
  }

  static func catalog(
    _ videos: [Video] = [], launches: [LaunchEntry] = [], generatedSecondsAgo: Double = 30
  ) -> Catalog {
    Catalog(
      generatedAt: now.addingTimeInterval(-generatedSecondsAgo), refreshSeconds: 60, videos: videos, launches: launches
    )
  }

  static func items(
    _ catalog: Catalog, offset: Double = 0, calendar: Calendar = NextFixture.calendar()
  ) -> [ShelfItem] {
    ShelfPlan.items(in: catalog, now: now, calendar: calendar, clockOffset: offset)
  }

  static func link(_ text: String) -> URL {
    URL(string: text)!
  }
}
