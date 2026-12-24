@testable import AdAstraCore
import Foundation

enum Fixture {
  static let liftoff = date("2026-12-23T20:00:00Z")

  static func date(_ string: String) -> Date {
    (try? Date(string, strategy: .iso8601)) ?? .distantPast
  }

  static func event(
    _ title: String, at: Int, kind: EventKind = .other, confirmed: Bool = false, before: Int = 10, after: Int = 35,
    outcome: EventOutcome? = nil
  ) -> LaunchEvent {
    LaunchEvent(
      kind: kind, title: title, at: at, isConfirmed: confirmed, clipBefore: before, clipAfter: after, outcome: outcome
    )
  }

  static func lifted(
    writtenAfter seconds: Double, events: [LaunchEvent] = [], liftoffAt: Date = liftoff
  ) -> LaunchFile {
    LaunchFile(
      id: "launch-a", generatedAt: liftoffAt.addingTimeInterval(seconds), status: .liftedOff,
      liftoffAt: liftoffAt, events: events
    )
  }

  static func scheduled(
    planned: Date, generated: Date, checked: Date, precision: PlannedPrecision = .minute
  ) -> LaunchFile {
    LaunchFile(
      id: "launch-a", generatedAt: generated, status: .scheduled, plannedLiftoffAt: planned,
      plannedPrecision: precision, clockCheckedAt: checked
    )
  }

  static func json(_ object: [String: Any]) -> Data {
    (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
  }

  static func launchJSON(_ changes: [String: Any?] = [:]) -> Data {
    var root: [String: Any] = [
      "schemaVersion": 1, "id": "launch-a", "generatedAt": "2026-12-23T20:00:00Z", "refreshSeconds": 5,
      "status": "lifted-off", "liftoffAt": "2026-12-23T19:00:00Z",
    ]
    for (key, value) in changes { root[key] = value }
    return json(root)
  }
}

extension Array {
  subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
