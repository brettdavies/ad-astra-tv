@testable import AdAstraCore
import XCTest

final class TitleHoldTests: XCTestCase {
  private let now = Fixture.date("2026-12-23T20:00:00Z")

  private func scheduled(planned ahead: Double, checked ago: Double = 5) -> Bool {
    let file = Fixture.scheduled(
      planned: now.addingTimeInterval(ahead), generated: now.addingTimeInterval(-1),
      checked: now.addingTimeInterval(-ago)
    )
    return TitleHold.holds(file: file, pictureDate: now, now: now)
  }

  func testLiftoffWithinAMinuteHoldsTheTitleAndBeyondItDoesNot() {
    XCTAssertTrue(scheduled(planned: 45))
    XCTAssertTrue(scheduled(planned: 60))
    XCTAssertFalse(scheduled(planned: 61))
    XCTAssertFalse(scheduled(planned: 250))
  }

  func testAStaleClockShowsNoLabelSoNothingIsDue() {
    XCTAssertFalse(scheduled(planned: 45, checked: 31))
  }

  func testNoLaunchFileHoldsNothing() {
    XCTAssertFalse(TitleHold.holds(file: nil, pictureDate: now, now: now))
  }

  func testTheNextEventWithinAMinuteAfterLiftoffHoldsTheTitle() {
    let events = [Fixture.event("Stage Separation", at: 160)]
    let file = Fixture.lifted(writtenAfter: 100, events: events)
    let picture = Fixture.liftoff.addingTimeInterval(105)
    XCTAssertTrue(TitleHold.holds(file: file, pictureDate: picture, now: Fixture.liftoff.addingTimeInterval(105)))
  }

  func testAnEventMoreThanAMinuteAwayDoesNotHold() {
    let events = [Fixture.event("Stage Separation", at: 260)]
    let file = Fixture.lifted(writtenAfter: 100, events: events)
    let moment = Fixture.liftoff.addingTimeInterval(105)
    XCTAssertFalse(TitleHold.holds(file: file, pictureDate: moment, now: moment))
  }

  func testAHoldOrACalledOffLaunchIsNotDue() {
    let held = LaunchFile(id: "a", generatedAt: now, status: .holding, clockCheckedAt: now)
    XCTAssertFalse(TitleHold.holds(file: held, pictureDate: now, now: now))
    let off = LaunchFile(id: "a", generatedAt: now, status: .scrubbed)
    XCTAssertFalse(TitleHold.holds(file: off, pictureDate: now, now: now))
  }
}
