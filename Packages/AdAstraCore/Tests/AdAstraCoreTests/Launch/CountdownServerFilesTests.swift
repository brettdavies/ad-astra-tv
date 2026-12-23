@testable import AdAstraCore
import XCTest

final class CountdownServerFilesTests: XCTestCase {
  private let start = Fixture.date("2026-12-23T18:48:56Z")
  private let calendar = NextFixture.calendar()

  private struct Served {
    let file: LaunchFile
    let listedAt: String?
  }

  private func served(_ status: String, planned: String?, refresh: Int) throws -> Served {
    var changes: [String: Any?] = [
      "id": "launch-2", "generatedAt": "2026-12-23T18:48:55Z", "refreshSeconds": refresh, "status": status,
      "liftoffAt": nil, "events": [],
    ]
    if let planned {
      changes["plannedLiftoffAt"] = planned
      changes["plannedPrecision"] = "minute"
    }
    if status != "scrubbed" { changes["clockCheckedAt"] = "2026-12-23T18:48:55Z" }
    return try Served(file: LaunchFile.decode(Fixture.launchJSON(changes)), listedAt: planned)
  }

  private func states(_ steps: [Served]) -> [NextLaunch.State] {
    var next = NextLaunch()
    return steps.enumerated().map { index, step in
      let now = start.addingTimeInterval(Double(index))
      let entries = [
        LaunchEntry(
          id: "launch-2", title: "Sample Launch 2", plannedLiftoffAt: step.listedAt.map(Fixture.date),
          plannedPrecision: step.listedAt == nil ? nil : .minute
        ),
        NextFixture.entry("launch-1", ahead: nil),
      ]
      let catalog = NextFixture.catalog(entries, at: now)
      next.update(catalog: catalog, file: nil, now: now, calendar: calendar)
      next.update(catalog: catalog, file: step.file, now: now, calendar: calendar)
      return next.state(now: now, calendar: calendar)
    }
  }

  func testAHoldASlipAndACallOffAsTheDevelopmentServerWritesThem() throws {
    let result = try states([
      served("scheduled", planned: "2026-12-23T18:58:54Z", refresh: 5),
      served("holding", planned: "2026-12-23T18:58:54Z", refresh: 5),
      served("scheduled", planned: "2026-12-23T19:28:54Z", refresh: 60),
      served("scrubbed", planned: nil, refresh: 5),
    ])

    guard case .ticking = result[0], case .ticking = result[2] else { return XCTFail("\(result)") }
    XCTAssertEqual(result[1], .hold)
    XCTAssertEqual(result[3], .calledOff)
  }

  func testACallOffWithNoHoldOrSlipShowsAtOnce() throws {
    let result = try states([
      served("scheduled", planned: "2026-12-23T18:58:54Z", refresh: 5),
      served("scrubbed", planned: nil, refresh: 5),
    ])

    XCTAssertEqual(result[1], .calledOff)
  }
}
