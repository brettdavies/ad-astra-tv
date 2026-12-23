@testable import AdAstraCore
import XCTest

final class LaunchFileLimitsTests: XCTestCase {
  func testAFileOverFiftyThousandBytesIsRefused() {
    let padded = Fixture.launchJSON(["padding": String(repeating: "x", count: 50000)])
    XCTAssertGreaterThan(padded.count, 50000)
    XCTAssertThrowsError(try LaunchFile.decode(padded)) { XCTAssertEqual($0 as? CatalogError, .tooLarge) }
    let moments = Fixture.json([
      "schemaVersion": 1, "videoId": "talk-1", "moments": [], "padding": String(repeating: "x", count: 50000),
    ])
    XCTAssertThrowsError(try MomentsFile.decode(moments)) { XCTAssertEqual($0 as? CatalogError, .tooLarge) }
  }

  func testOnlyTheFirstTwentyEventsAndFortyMomentsAreKept() throws {
    let events = (1 ... 25).map { ["kind": "other", "title": "Event \($0)", "at": $0] as [String: Any] }
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events]))
    XCTAssertEqual(file.events.count, 20)
    XCTAssertEqual(file.events.last?.title, "Event 20")
    let moments = (0 ..< 45).map { ["title": "Moment \($0)", "at": $0] as [String: Any] }
    let listed = try MomentsFile.decode(Fixture.json(["schemaVersion": 1, "videoId": "talk-1", "moments": moments]))
    XCTAssertEqual(listed.entries.count, 40)
  }

  func testATitleIsLimitedToThirtyTwoScalarsAndHoldsNoControlOrDirectionCharacters() throws {
    let marks = String(repeating: "\u{0301}", count: 31)
    let titles = [
      "e" + marks, "e" + marks + "\u{0301}", "Line\nbreak", "Over\u{202E}ride", "Isolate\u{2067}", "Mark\u{200F}",
      "Booster \u{1F680}",
    ]
    let events = titles.enumerated().map { ["kind": "other", "title": $1, "at": $0 + 1] as [String: Any] }
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events]))
    XCTAssertEqual(file.events.map(\.title), ["e" + marks, "Booster \u{1F680}"])
    let moments = titles.enumerated().map { ["title": $1, "at": $0] as [String: Any] }
    let listed = try MomentsFile.decode(Fixture.json(["schemaVersion": 1, "videoId": "talk-1", "moments": moments]))
    XCTAssertEqual(listed.entries.map(\.title), ["e" + marks, "Booster \u{1F680}"])
  }

  func testAnEventOrEntryOutsideItsLimitsIsSkipped() throws {
    let events: [[String: Any]] = [
      ["kind": "other", "title": "Zero", "at": 0],
      ["kind": "other", "title": "Late", "at": 2_592_001],
      ["kind": "other", "title": "Edge", "at": 2_592_000],
      ["kind": "other", "title": "Before301", "at": 5, "clipBefore": 301],
      ["kind": "other", "title": "Before300", "at": 6, "clipBefore": 300],
      ["kind": "other", "title": "After601", "at": 7, "clipAfter": 601],
      ["kind": "other", "title": "After4", "at": 8, "clipAfter": 4],
      ["kind": "other", "title": "After600", "at": 9, "clipAfter": 600],
      ["kind": "other", "title": String(repeating: "x", count: 33), "at": 10],
      ["kind": "other", "title": String(repeating: "x", count: 32), "at": 11],
    ]
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events]))
    XCTAssertEqual(file.events.map(\.title), ["Before300", "After600", String(repeating: "x", count: 32), "Edge"])
    let moments: [[String: Any]] = [
      ["title": "Start", "at": 0], ["title": "Edge", "at": 2_592_000], ["title": "Late", "at": 2_592_001],
      ["title": "Negative", "at": -1],
    ]
    let listed = try MomentsFile.decode(Fixture.json(["schemaVersion": 1, "videoId": "talk-1", "moments": moments]))
    XCTAssertEqual(listed.entries.map(\.title), ["Start", "Edge"])
  }
}
