@testable import AdAstraCore
import XCTest

final class LaunchFileOutcomeTests: XCTestCase {
  private func events(_ list: [[String: Any]]) throws -> [LaunchEvent] {
    try LaunchFile.decode(Fixture.launchJSON(["events": list])).events
  }

  private func landing(_ extra: [String: Any] = [:], kind: String = "land-catch") -> [String: Any] {
    ["kind": kind, "title": "Booster Catch", "at": 400].merging(extra) { $1 }
  }

  private let other: [String: Any] = ["kind": "other", "title": "Max Q", "at": 68]

  func testAKnownOutcomeIsKeptAndTheEventIsNotConfirmed() throws {
    for (value, outcome) in [("aborted", EventOutcome.aborted), ("lost", .lost)] {
      let event = try XCTUnwrap(events([landing(["outcome": value])]).first)
      XCTAssertEqual(event.outcome, outcome)
      XCTAssertFalse(event.isConfirmed)
    }
  }

  func testAMissingNullUnknownOrWronglyTypedOutcomeIsNoneAndTheEventStays() throws {
    let values: [Any] = [NSNull(), "exploded", "Lost", "", 3, true, ["lost"], ["a": "lost"]]
    XCTAssertNil(try events([other, landing()])[safe: 1]?.outcome)
    for value in values {
      let list = try events([other, landing(["outcome": value])])
      XCTAssertEqual(list.map(\.title), ["Max Q", "Booster Catch"], "\(value)")
      XCTAssertNil(list[safe: 1]?.outcome, "\(value)")
    }
  }

  func testOnlyALandingOrCatchCanHaveOne() throws {
    for kind in ["other", "deploy", "stage-separation"] {
      let event = try XCTUnwrap(events([landing(["outcome": "lost"], kind: kind)]).first)
      XCTAssertNil(event.outcome, kind)
    }
  }

  func testConfirmedBesideAKnownOutcomeMakesTheEventNeither() throws {
    for value in ["aborted", "lost"] {
      let list = try events([other, landing(["outcome": value, "confirmed": true])])
      XCTAssertEqual(list.map(\.title), ["Max Q", "Booster Catch"])
      XCTAssertNil(list[safe: 1]?.outcome)
      XCTAssertFalse(list[safe: 1]?.isConfirmed ?? true)
    }
  }

  func testConfirmedBesideAnUnknownOutcomeIsStillAConfirmedLanding() throws {
    let event = try XCTUnwrap(events([landing(["outcome": "exploded", "confirmed": true])]).first)
    XCTAssertTrue(event.isConfirmed)
    XCTAssertNil(event.outcome)
  }

  func testNotConfirmedBesideAnOutcomeKeepsTheOutcome() throws {
    let event = try XCTUnwrap(events([landing(["outcome": "lost", "confirmed": false])]).first)
    XCTAssertEqual(event.outcome, .lost)
    XCTAssertFalse(event.isConfirmed)
  }
}
