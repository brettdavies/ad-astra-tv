@testable import AdAstraCore
import XCTest

final class LaunchFileExactTimeTests: XCTestCase {
  private let liftoff = Fixture.date("2026-12-23T19:00:00Z")
  private let events: [[String: Any]] = [["kind": "other", "title": "Max Q", "at": 58]]

  private func decode(_ changes: [String: Any?]) throws -> LaunchFile {
    try LaunchFile.decode(Fixture.launchJSON(changes.merging(["events": events]) { first, _ in first }))
  }

  private func exact(_ value: Any?) throws -> Date? {
    let file = try decode(["liftoffExactAt": value])
    XCTAssertEqual(file.liftoffAt, liftoff, "\(String(describing: value)) dropped liftoffAt")
    XCTAssertEqual(file.events.map(\.title), ["Max Q"], "\(String(describing: value)) dropped the events")
    return file.liftoffExactAt
  }

  func testOneTwoAndThreeDecimalsReadTheSameTimeToTheMillisecond() throws {
    let tenths = try exact("2026-12-23T19:00:00.5Z")
    let hundredths = try exact("2026-12-23T19:00:00.50Z")
    let thousandths = try exact("2026-12-23T19:00:00.500Z")
    XCTAssertEqual(tenths, liftoff.addingTimeInterval(0.5))
    XCTAssertEqual(hundredths, tenths)
    XCTAssertEqual(thousandths, tenths)
    XCTAssertEqual(try XCTUnwrap(exact("2026-12-23T19:00:00.4Z")).timeIntervalSince(liftoff), 0.4, accuracy: 1e-6)
    XCTAssertEqual(try XCTUnwrap(exact("2026-12-23T19:00:00.125Z")).timeIntervalSince(liftoff), 0.125, accuracy: 1e-6)
    XCTAssertEqual(try XCTUnwrap(exact("2026-12-23T19:00:00.001Z")).timeIntervalSince(liftoff), 0.001, accuracy: 1e-6)
  }

  func testADecimalTimeBeforeTheWholeSecondCountsFromTheSecondItNames() throws {
    let before = try decode(["liftoffAt": "2026-07-25T15:51:58Z", "liftoffExactAt": "2026-07-25T15:51:57.5Z"])
    XCTAssertEqual(try XCTUnwrap(before.liftoffExactAt).timeIntervalSince(try XCTUnwrap(before.liftoffAt)), -0.5)
  }

  func testAFileWithoutTheFieldHasNoExactTime() throws {
    XCTAssertNil(try decode([:]).liftoffExactAt)
  }

  func testAFormThatIsNotUtcWithOneToThreeDecimalsReadsAsNothingAndKeepsTheFile() throws {
    let forms: [Any?] = [
      "2026-12-23T19:00:00Z", "2026-12-23T19:00:00.5000Z", "2026-12-23T19:00:00.5+00:00", "2026-12-23T19:00:00.5+01:00",
      "2026-12-23T19:00:00.5", "2026-12-23T19:00:00.5z", "2026-12-23T19:00:00.Z", "2026-12-23T19:00:00,5Z",
      "2026-12-23 19:00:00.5Z", "2026-13-23T19:00:00.5Z", "soon", "", 1_800_000_000.5, 3, true, [String](), [String: String](),
      NSNull(), nil,
    ]
    for form in forms {
      XCTAssertNil(try exact(form), "\(String(describing: form))")
    }
  }

  func testATimeAtLeastASecondFromLiftoffAtReadsAsNothingAndKeepsTheFile() throws {
    for form in [
      "2026-12-23T18:59:59.000Z", "2026-12-23T19:00:01.000Z", "2026-12-23T18:59:59.0Z", "2026-12-23T19:00:01.0Z",
      "2026-12-23T18:59:58.999Z", "2026-12-23T19:00:01.001Z", "2026-12-23T19:01:00.5Z",
    ] {
      XCTAssertNil(try exact(form), form)
    }
  }

  func testATimeLessThanASecondFromLiftoffAtIsKept() throws {
    XCTAssertEqual(try XCTUnwrap(exact("2026-12-23T18:59:59.100Z")).timeIntervalSince(liftoff), -0.9, accuracy: 1e-6)
    XCTAssertEqual(try XCTUnwrap(exact("2026-12-23T19:00:00.900Z")).timeIntervalSince(liftoff), 0.9, accuracy: 1e-6)
    XCTAssertNotNil(try exact("2026-12-23T18:59:59.001Z"))
    XCTAssertNotNil(try exact("2026-12-23T19:00:00.999Z"))
  }

  func testOnlyALiftedOffFileKeepsTheTime() throws {
    let plan: [String: Any?] = [
      "plannedLiftoffAt": "2026-12-23T19:00:00Z", "plannedPrecision": "minute", "clockCheckedAt": "2026-12-23T18:59:50Z",
      "liftoffExactAt": "2026-12-23T19:00:00.5Z",
    ]
    for status in ["scheduled", "holding", "scrubbed"] {
      let file = try decode(plan.merging(["status": status]) { first, _ in first })
      XCTAssertNil(file.liftoffExactAt, status)
      XCTAssertEqual(file.liftoffAt, liftoff, status)
    }
    XCTAssertNotNil(try decode(plan.merging(["status": "lifted-off"]) { first, _ in first }).liftoffExactAt)
  }

  func testEveryOtherTimeStaysInWholeSeconds() {
    for key in ["generatedAt", "liftoffAt", "clockCheckedAt", "plannedLiftoffAt"] {
      XCTAssertThrowsError(try decode([key: "2026-12-23T19:00:00.5Z", "plannedPrecision": "minute"]), key)
    }
  }

  func testTheMomentsAndTheDateOfAnEventDoNotUseTheExactTime() {
    let list = [Fixture.event("Max Q", at: 58), Fixture.event("Catch", at: 389, kind: .landCatch, confirmed: true)]
    let plain = Fixture.lifted(writtenAfter: 5000, events: list, liftoffAt: liftoff)
    var exact = plain
    exact.liftoffExactAt = liftoff.addingTimeInterval(0.4)
    XCTAssertEqual(Moments.list(from: exact, liveEdge: nil), Moments.list(from: plain, liveEdge: nil))
    for event in list {
      XCTAssertEqual(exact.date(of: event), plain.date(of: event))
      XCTAssertEqual(exact.date(of: event), liftoff.addingTimeInterval(Double(event.at)))
    }
  }
}
