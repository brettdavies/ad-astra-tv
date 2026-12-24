@testable import AdAstraCore
import Foundation

enum TogetherFixture {
  static let liftoff = Date(timeIntervalSince1970: 1_800_000_000)

  static func past(_ id: String, launchID: String? = "launch-a", live: Bool = false) -> Video {
    Video(
      id: id, kind: .broadcast, title: id, description: "", date: liftoff.addingTimeInterval(-3000),
      state: live ? .live : .ended, streamURL: URL(string: "https://example.com/\(id).m3u8"), durationSeconds: 7200,
      launchID: launchID
    )
  }

  static func file(
    status: LaunchStatus = .liftedOff, liftoffAt: Date? = liftoff, events: [LaunchEvent] = [], writtenAfter: Double = 5000,
    liftoffExactAt: Date? = nil, signed: Bool = true
  ) -> LaunchFile {
    LaunchFile(
      id: "launch-a", generatedAt: liftoff.addingTimeInterval(writtenAfter), status: status, liftoffAt: liftoffAt,
      events: events, liftoffExactAt: liftoffExactAt, isLiftoffSignedOff: signed
    )
  }

  static func moments(_ events: [(String, Int)]) -> [Moment] {
    let list = events.map { LaunchEvent(title: $0.0, at: $0.1) }
    return Moments.list(from: file(events: list), liveEdge: nil)
  }
}
