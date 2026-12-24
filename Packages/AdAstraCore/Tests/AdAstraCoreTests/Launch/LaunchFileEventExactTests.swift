@testable import AdAstraCore
import XCTest

final class LaunchFileEventExactTests: XCTestCase {
  private let liftoff = Fixture.date("2026-12-23T19:00:00Z")

  private func decode(_ exactAt: Any?, status: String = "lifted-off", extra: [String: Any?] = [:]) throws -> LaunchFile {
    var event: [String: Any] = ["kind": "other", "title": "Max Q", "at": 58]
    if let exactAt { event["exactAt"] = exactAt }
    let file: [String: Any?] = [
      "status": status, "plannedLiftoffAt": "2026-12-23T19:00:00Z", "plannedPrecision": "minute",
      "clockCheckedAt": "2026-12-23T18:59:50Z", "events": [event],
    ]
    return try LaunchFile.decode(Fixture.launchJSON(file.merging(extra) { first, _ in first }))
  }

  private func exact(_ value: Any?, status: String = "lifted-off") throws -> Date? {
    let file = try decode(value, status: status)
    XCTAssertEqual(file.events.map(\.title), ["Max Q"], "\(String(describing: value)) dropped the event")
    XCTAssertEqual(file.date(of: file.events[0]) == file.events[0].exactAt, file.events[0].exactAt != nil)
    return file.events[0].exactAt
  }

  private var planned: Date { liftoff.addingTimeInterval(58) }

  func testOneTwoAndThreeDecimalsReadTheSameTimeToTheMillisecond() throws {
    let tenths = try exact("2026-12-23T19:00:58.5Z")
    XCTAssertEqual(tenths, planned.addingTimeInterval(0.5))
    XCTAssertEqual(try exact("2026-12-23T19:00:58.50Z"), tenths)
    XCTAssertEqual(try exact("2026-12-23T19:00:58.500Z"), tenths)
    XCTAssertEqual(try XCTUnwrap(exact("2026-12-23T19:00:58.125Z")).timeIntervalSince(planned), 0.125, accuracy: 1e-6)
  }

  func testAFormThatIsNotUtcWithOneToThreeDecimalsReadsAsNothingAndKeepsTheEvent() throws {
    let forms: [Any?] = [
      "2026-12-23T19:00:58Z", "2026-12-23T19:00:58.5000Z", "2026-12-23T19:00:58.5+00:00", "2026-12-23T19:00:58.5",
      "2026-12-23T19:00:58.5z", "2026-12-23T19:00:58,5Z", "2026-13-23T19:00:58.5Z", "soon", "", nil,
    ]
    for form in forms { XCTAssertNil(try exact(form), "\(String(describing: form))") }
  }

  func testAValueOfTheWrongTypeLosesTheFieldAndNeverTheEvent() throws {
    for value in [1_800_000_000.5, 3, true, [String](), [String: String](), NSNull()] as [Any] {
      XCTAssertNil(try exact(value), "\(value)")
    }
  }

  func testAtLeastASecondFromTheListedTimeReadsAsNothingAndLessThanASecondIsKept() throws {
    for form in ["2026-12-23T19:00:57.000Z", "2026-12-23T19:00:59.000Z", "2026-12-23T19:00:56.9Z", "2026-12-23T19:01:00.5Z"] {
      XCTAssertNil(try exact(form), form)
    }
    XCTAssertEqual(try XCTUnwrap(exact("2026-12-23T19:00:57.001Z")).timeIntervalSince(planned), -0.999, accuracy: 1e-6)
    XCTAssertEqual(try XCTUnwrap(exact("2026-12-23T19:00:58.999Z")).timeIntervalSince(planned), 0.999, accuracy: 1e-6)
  }

  func testOnlyALiftedOffFileKeepsTheTime() throws {
    for status in ["scheduled", "holding", "scrubbed"] {
      let file = try decode("2026-12-23T19:00:58.5Z", status: status)
      XCTAssertNil(file.events.first?.exactAt, status)
      XCTAssertEqual(file.events.map(\.title), ["Max Q"], status)
    }
    XCTAssertNotNil(try exact("2026-12-23T19:00:58.5Z"))
  }

  func testWithoutAnExactTimeTheDateIsLiftoffAtPlusAt() throws {
    let file = try decode(nil)
    XCTAssertNil(file.events[0].exactAt)
    XCTAssertEqual(file.date(of: file.events[0]), planned)
  }

  func testTheTimeDoesNotNeedAnExactLiftoffAndWorksBesideOne() throws {
    let alone = try decode("2026-12-23T19:00:58.4Z")
    XCTAssertNil(alone.liftoffExactAt)
    XCTAssertEqual(alone.date(of: alone.events[0]), planned.addingTimeInterval(0.4))
    let both = try decode("2026-12-23T19:00:58.4Z", extra: ["liftoffExactAt": "2026-12-23T19:00:00.3Z"])
    XCTAssertNotNil(both.liftoffExactAt)
    XCTAssertEqual(both.date(of: both.events[0]), planned.addingTimeInterval(0.4))
  }

  func testTheOrderAndTheIdentityOfEventsStayOnTheWholeSecond() throws {
    let events: [[String: Any]] = [
      ["kind": "other", "title": "Late", "at": 60, "exactAt": "2026-12-23T19:00:59.2Z"],
      ["kind": "other", "title": "Early", "at": 59, "exactAt": "2026-12-23T19:00:59.9Z"],
    ]
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events]))
    XCTAssertEqual(file.events.map(\.title), ["Early", "Late"])
    XCTAssertEqual(file.events.map(\.at), [59, 60])
  }
}
