@testable import AdAstraCore
import XCTest

final class NextLaunchRescheduleTests: XCTestCase {
  private let now = NextFixture.now
  private let calendar = NextFixture.calendar()

  private func calledOff(_ id: String = "a", at date: Date? = nil) -> LaunchFile {
    LaunchFile(id: id, generatedAt: date ?? now, status: .scrubbed)
  }

  private func plan(_ next: NextLaunch, _ date: Date) -> NextLaunch.State {
    next.state(now: date, calendar: calendar)
  }

  func testACalledOffLaunchComesBackWhenItsDateChangesWhileTheOldMessageIsStillShown() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 600)], file: NextFixture.scheduled(ahead: 600))
    let moved = [NextFixture.entry("a", ahead: 7200)]
    let planned = now.addingTimeInterval(7200)
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600)]), file: calledOff(), now: now)
    XCTAssertEqual(plan(next, now), .calledOff)
    let later = now.addingTimeInterval(10)
    next.update(catalog: NextFixture.catalog(moved, at: later), file: calledOff(), now: later)
    XCTAssertEqual(plan(next, later), .calledOff)
    let expired = now.addingTimeInterval(31)
    next.update(catalog: NextFixture.catalog(moved, at: expired), file: calledOff(), now: expired)
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(plan(next, expired), .ticking(remaining: 7169, planned: planned))
    let fresh = NextFixture.scheduled(ahead: 7169, at: expired)
    next.update(catalog: NextFixture.catalog(moved, at: expired), file: fresh, now: expired)
    XCTAssertEqual(plan(next, expired), .ticking(remaining: 7169, planned: planned))
    XCTAssertTrue(next.startsAutomatically(now: expired))
  }

  func testANewDateAndTheEndOfTheCalledOffMessageArrivingTogetherKeepTheLaunch() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 600)])
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600)]), file: calledOff(), now: now)
    let expired = now.addingTimeInterval(31)
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 7200)], at: expired), file: calledOff(), now: expired)
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(plan(next, expired), .ticking(remaining: 7169, planned: now.addingTimeInterval(7200)))
  }

  func testACalledOffLaunchStaysGoneUntilItsManifestTimeChanges() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: calledOff())
    let expired = now.addingTimeInterval(31)
    next.update(catalog: NextFixture.catalog(entries, at: expired), file: calledOff(), now: expired)
    XCTAssertNil(next.launchID)
    next.update(catalog: NextFixture.catalog(entries, at: expired), file: nil, now: expired)
    XCTAssertNil(next.launchID)
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 900)], at: expired), file: nil, now: expired)
    XCTAssertEqual(next.launchID, "a")
  }

  func testThreeCalledOffLaunchesAreEachShownOnceInTurn() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 700), NextFixture.entry("c", ahead: 800)]
    var next = NextFixture.tracking(entries, file: calledOff("a"))
    var date = now
    for (finished, following) in [("a", "b"), ("b", "c")] {
      next.update(catalog: NextFixture.catalog(entries, at: date), file: calledOff(finished, at: date), now: date)
      XCTAssertEqual(next.launchID, finished)
      date = date.addingTimeInterval(31)
      next.update(catalog: NextFixture.catalog(entries, at: date), file: calledOff(finished, at: date.addingTimeInterval(-31)), now: date)
      XCTAssertEqual(next.launchID, following)
    }
    next.update(catalog: NextFixture.catalog(entries, at: date), file: nil, now: date)
    XCTAssertEqual(next.launchID, "c")
  }

  func testACalledOffLaunchStaysCalledOffWhenItsFileGoesAwayAndExpiresAsUsual() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 600)], file: calledOff())
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600)]), file: nil, now: now)
    XCTAssertEqual(plan(next, now), .calledOff)
    XCTAssertFalse(next.startsAutomatically(now: now))
    let expired = now.addingTimeInterval(31)
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600)], at: expired), file: nil, now: expired)
    XCTAssertNil(next.launchID)
  }

  func testAHoldOrNoFileAfterASlipKeepsTheSlippedTimeAndWhatItMovedFrom() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    next.update(catalog: NextFixture.catalog(entries), file: NextFixture.scheduled(ahead: 1800), now: now)
    let hold = LaunchFile(id: "a", generatedAt: now, status: .holding, clockCheckedAt: now)
    next.update(catalog: NextFixture.catalog(entries), file: hold, now: now)
    XCTAssertEqual(next.movedFrom, now.addingTimeInterval(600))
    XCTAssertEqual(plan(next, now), .hold)
    next.update(catalog: NextFixture.catalog(entries), file: nil, now: now)
    XCTAssertEqual(next.movedFrom, now.addingTimeInterval(600))
    XCTAssertEqual(plan(next, now), .ticking(remaining: 1800, planned: now.addingTimeInterval(1800)))
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 3000)]), file: nil, now: now)
    XCTAssertEqual(plan(next, now), .ticking(remaining: 3000, planned: now.addingTimeInterval(3000)))
    XCTAssertEqual(next.movedFrom, now.addingTimeInterval(1800))
  }

  func testAPlaceholderTimeOnADateOnlyPlanIsNotShownAsAnEarlierTime() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 4 * 86400, precision: .day)])
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 3600)]), file: nil, now: now)
    XCTAssertNil(next.movedFrom)
    XCTAssertEqual(next.plannedLine(now: now, calendar: calendar), "Planned for today at 1:00 PM")
  }

  func testAChangeWithinOneMinuteIsNotASlip() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    next.update(catalog: NextFixture.catalog(entries), file: NextFixture.scheduled(ahead: 630), now: now)
    XCTAssertNil(next.movedFrom)
    next.update(catalog: NextFixture.catalog(entries), file: NextFixture.scheduled(ahead: 660), now: now)
    XCTAssertEqual(next.movedFrom, now.addingTimeInterval(630))
  }

  func testADateOnlyLaunchStaysCurrentUntilTheViewersDayEnds() {
    let planned = now.addingTimeInterval(-3600)
    let next = NextFixture.tracking([NextFixture.entry("a", ahead: -3600, precision: .day)])
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(plan(next, now), .dateOnly(planned))
    XCTAssertEqual(plan(next, now.addingTimeInterval(12 * 3600 - 1)), .dateOnly(planned))
    XCTAssertEqual(plan(next, now.addingTimeInterval(12 * 3600)), .passed)
    XCTAssertFalse(next.startsAutomatically(now: now))
  }

  func testADateOnlyLaunchFromMoreThanADayAgoIsNotChosen() {
    XCTAssertNil(NextFixture.tracking([NextFixture.entry("a", ahead: -86401, precision: .day)]).launchID)
    XCTAssertNil(NextFixture.tracking([NextFixture.entry("a", ahead: -1, precision: .minute)]).launchID)
  }

  func testTheDayCountDoesNotWaitForAFreshManifest() {
    let entries = [NextFixture.entry("a", ahead: 4 * 86400)]
    let next = NextFixture.tracking(entries, age: 3600)
    XCTAssertEqual(plan(next, now), .days(4, planned: now.addingTimeInterval(4 * 86400)))
  }
}
