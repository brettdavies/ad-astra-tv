@testable import AdAstraCore
import XCTest

final class LaunchFileTests: XCTestCase {
  func testALaunchFileDecodesWithSortedEventsAndDefaults() throws {
    let events: [[String: Any]] = [
      ["kind": "land-catch", "title": "Catch", "at": 389, "confirmed": true, "clipBefore": 30],
      ["kind": "other", "title": "Max Q", "at": 58],
      ["kind": "deploy", "title": "Deploy", "at": 2087, "clipAfter": 60],
    ]
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events]))
    XCTAssertEqual(file.id, "launch-a")
    XCTAssertEqual(file.status, .liftedOff)
    XCTAssertEqual(file.liftoffAt, Fixture.date("2026-12-23T19:00:00Z"))
    XCTAssertEqual(
      file.events,
      [
        Fixture.event("Max Q", at: 58),
        Fixture.event("Catch", at: 389, kind: .landCatch, confirmed: true, before: 30),
        Fixture.event("Deploy", at: 2087, kind: .deploy, after: 60),
      ]
    )
  }

  func testAnUnknownEventKindReadsAsOtherAndUnknownFieldsAreIgnored() throws {
    let events: [[String: Any]] = [["kind": "fireworks", "title": "Fireworks", "at": 5, "extra": 1]]
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events, "novel": "x"]))
    XCTAssertEqual(file.events.map(\.kind), [.other])
  }

  func testBadEventsAreSkippedAndTheRestStay() throws {
    let events: [[String: Any]] = [
      ["kind": "other", "title": "Zero", "at": 0],
      ["kind": "other", "title": "Far", "at": 2_592_001],
      ["kind": "other", "title": "Long lead", "at": 10, "clipBefore": 301],
      ["kind": "other", "title": "Short tail", "at": 11, "clipAfter": 4],
      ["kind": "other", "title": " padded ", "at": 12],
      ["kind": "other", "title": "", "at": 13],
      ["kind": "other", "title": "Huge", "at": 1e19],
      ["kind": "other", "title": "Missing time"],
      ["kind": "other", "title": "Good", "at": 14],
    ]
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events]))
    XCTAssertEqual(file.events.map(\.title), ["Good"])
  }

  func testOnlyALandingOrCatchCanBeConfirmed() throws {
    let events: [[String: Any]] = [["kind": "other", "title": "Max Q", "at": 58, "confirmed": true]]
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events]))
    XCTAssertEqual(file.events.map(\.isConfirmed), [false])
  }

  func testRefreshSecondsAreHeldBetweenFiveAndThreeThousandSixHundred() throws {
    XCTAssertEqual(try LaunchFile.decode(Fixture.launchJSON(["refreshSeconds": 1])).refreshSeconds, 5)
    XCTAssertEqual(try LaunchFile.decode(Fixture.launchJSON(["refreshSeconds": 99999])).refreshSeconds, 3600)
    XCTAssertEqual(try LaunchFile.decode(Fixture.launchJSON(["refreshSeconds": 60])).refreshSeconds, 60)
  }

  func testAFileThatIsNotUsableIsRefused() {
    XCTAssertThrowsError(try LaunchFile.decode(Data("nope".utf8))) { XCTAssertEqual($0 as? CatalogError, .notJSON) }
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(["schemaVersion": 2]))) {
      XCTAssertEqual($0 as? CatalogError, .unsupportedVersion)
    }
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(["status": "paused"])))
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(["id": "bad id"])))
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(["generatedAt": "2026-12-23T20:00:00.5Z"])))
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(["refreshSeconds": nil])))
  }

  func testEachStatusNeedsTheFieldsTheContractRequiresOfIt() {
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(["liftoffAt": nil])))
    let scheduled: [String: Any?] = ["status": "scheduled", "liftoffAt": nil]
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(scheduled)))
    let noClock: [String: Any?] = [
      "status": "scheduled", "liftoffAt": nil, "plannedLiftoffAt": "2026-12-23T20:00:00Z", "plannedPrecision": "minute",
    ]
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(noClock)))
    let noPrecision: [String: Any?] = [
      "status": "scheduled", "liftoffAt": nil, "plannedLiftoffAt": "2026-12-23T20:00:00Z",
      "clockCheckedAt": "2026-12-23T19:59:55Z",
    ]
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(noPrecision)))
    XCTAssertThrowsError(try LaunchFile.decode(Fixture.launchJSON(["status": "holding", "liftoffAt": nil])))
  }

  func testAScheduledHoldingAndScrubbedFileDecode() throws {
    let planned: [String: Any?] = [
      "status": "scheduled", "liftoffAt": nil, "plannedLiftoffAt": "2026-12-23T20:00:00Z", "plannedPrecision": "minute",
      "clockCheckedAt": "2026-12-23T19:59:55Z",
    ]
    let scheduled = try LaunchFile.decode(Fixture.launchJSON(planned))
    XCTAssertEqual(scheduled.plannedLiftoffAt, Fixture.liftoff)
    XCTAssertEqual(scheduled.plannedPrecision, .minute)
    XCTAssertEqual(scheduled.clockCheckedAt, Fixture.liftoff.addingTimeInterval(-5))
    let holding = try LaunchFile.decode(
      Fixture.launchJSON(["status": "holding", "liftoffAt": nil, "clockCheckedAt": "2026-12-23T19:59:55Z"])
    )
    XCTAssertEqual(holding.status, .holding)
    let scrubbed = try LaunchFile.decode(Fixture.launchJSON(["status": "scrubbed", "liftoffAt": nil]))
    XCTAssertEqual(scrubbed.status, .scrubbed)
  }

  func testAnEventTimeIsLiftoffPlusItsSeconds() {
    let file = Fixture.lifted(writtenAfter: 100, events: [Fixture.event("Max Q", at: 58)])
    XCTAssertEqual(file.date(of: Fixture.event("Max Q", at: 58)), Fixture.liftoff.addingTimeInterval(58))
    let ahead = LaunchFile(id: "a", generatedAt: Fixture.liftoff, status: .scheduled)
    XCTAssertNil(ahead.date(of: Fixture.event("Max Q", at: 58)))
  }

  func testAgeLimitsHoldOnBothSides() {
    let now = Fixture.liftoff
    let file = Fixture.scheduled(
      planned: now, generated: now.addingTimeInterval(-29.9), checked: now.addingTimeInterval(-29.9)
    )
    XCTAssertTrue(file.isUpdated(within: 30, now: now))
    XCTAssertTrue(file.clockIsFresh(now: now))
    let old = Fixture.scheduled(planned: now, generated: now.addingTimeInterval(-30), checked: now.addingTimeInterval(-30))
    XCTAssertFalse(old.isUpdated(within: 30, now: now))
    XCTAssertFalse(old.clockIsFresh(now: now))
    let future = Fixture.scheduled(planned: now, generated: now.addingTimeInterval(20), checked: now.addingTimeInterval(20))
    XCTAssertTrue(future.isUpdated(within: 30, now: now))
    XCTAssertTrue(future.clockIsFresh(now: now))
    let edge = Fixture.scheduled(planned: now, generated: now.addingTimeInterval(30), checked: now.addingTimeInterval(30))
    XCTAssertTrue(edge.isUpdated(within: 30, now: now))
    XCTAssertTrue(edge.clockIsFresh(now: now))
    let ahead = Fixture.scheduled(planned: now, generated: now.addingTimeInterval(31), checked: now.addingTimeInterval(31))
    XCTAssertFalse(ahead.isUpdated(within: 30, now: now))
    XCTAssertFalse(ahead.isUpdated(within: 120, now: now))
    XCTAssertFalse(ahead.clockIsFresh(now: now))
    let noClock = LaunchFile(id: "a", generatedAt: now, status: .scrubbed)
    XCTAssertFalse(noClock.clockIsFresh(now: now))
  }

  func testAMomentsFileDecodesSortedWithNoDefaultsNeeded() throws {
    let data = Fixture.json([
      "schemaVersion": 1, "videoId": "talk-1",
      "moments": [
        ["title": "The Return", "at": 65, "clipAfter": 20], ["title": "Opening", "at": 0], ["title": "", "at": 3],
        ["title": "Late", "at": 2_592_001],
      ],
    ])
    let file = try MomentsFile.decode(data)
    XCTAssertEqual(file.videoID, "talk-1")
    XCTAssertEqual(file.entries.map(\.title), ["Opening", "The Return"])
    XCTAssertEqual(file.entries.map(\.at), [0, 65])
    XCTAssertThrowsError(try MomentsFile.decode(Fixture.json(["schemaVersion": 1, "videoId": "bad id", "moments": []])))
    XCTAssertThrowsError(try MomentsFile.decode(Fixture.json(["schemaVersion": 3, "videoId": "talk-1", "moments": []])))
  }

  func testOnlyATrueSignOffCountsForTheLiftoffAndForAnEventAndAnythingElseCostsNeitherTheFileNorTheEvent() throws {
    let values: [(String, Any?)] = [
      ("yes", true), ("missing", nil), ("no", false), ("null", NSNull()), ("text", "yes"), ("number", 1),
    ]
    let events = values.enumerated().map { index, entry -> [String: Any] in
      var event: [String: Any] = ["kind": "land-catch", "title": entry.0, "at": 100 + index, "confirmed": true]
      if let value = entry.1 { event["atSignedOff"] = value }
      return event
    }
    let expected = [true, false, false, false, false, false]
    for (index, entry) in values.enumerated() {
      var changes: [String: Any?] = ["events": events]
      if let value = entry.1 { changes["liftoffAtSignedOff"] = value }
      let file = try LaunchFile.decode(Fixture.launchJSON(changes))
      XCTAssertEqual(file.isLiftoffSignedOff, expected[index], entry.0)
      XCTAssertEqual(file.liftoffAt, Fixture.date("2026-12-23T19:00:00Z"), entry.0)
      XCTAssertEqual(file.events.map(\.isSignedOff), expected, entry.0)
      XCTAssertEqual(file.events.map(\.isConfirmed), Array(repeating: true, count: 6), entry.0)
    }
  }
}
