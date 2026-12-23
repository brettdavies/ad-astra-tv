@testable import AdAstraCore
import XCTest

final class NextLaunchEpisodeTests: XCTestCase {
  private let now = NextFixture.now
  private let calendar = NextFixture.calendar()

  private func calledOff(at date: Date? = nil) -> LaunchFile {
    LaunchFile(id: "a", generatedAt: date ?? now, status: .scrubbed)
  }

  private func apply(
    _ next: inout NextLaunch, _ entries: [LaunchEntry], file: LaunchFile?, at date: Date? = nil
  ) {
    let moment = date ?? now
    next.update(catalog: NextFixture.catalog(entries, at: moment), file: file, now: moment, calendar: calendar)
  }

  func testASecondCallOffIsNotJudgedByTheTimeOfTheFirst() {
    let first = [NextFixture.entry("a", ahead: 600)]
    let second = [NextFixture.entry("a", ahead: 7200)]
    var next = NextFixture.tracking(first, file: NextFixture.scheduled(ahead: 600))
    apply(&next, first, file: calledOff())
    let resumed = now.addingTimeInterval(10)
    apply(&next, second, file: NextFixture.scheduled(ahead: 7190, at: resumed), at: resumed)
    let again = now.addingTimeInterval(20)
    apply(&next, second, file: calledOff(at: again), at: again)
    let expired = again.addingTimeInterval(31)
    apply(&next, second, file: calledOff(at: again), at: expired)
    XCTAssertNil(next.launchID)
  }

  func testACallOffAfterASlipStaysDismissedWhenTheManifestCatchesUp() {
    let lagging = [NextFixture.entry("a", ahead: 600)]
    let caughtUp = [NextFixture.entry("a", ahead: 1800)]
    var next = NextFixture.tracking(lagging, file: NextFixture.scheduled(ahead: 600))
    apply(&next, lagging, file: NextFixture.scheduled(ahead: 1800))
    apply(&next, lagging, file: calledOff())
    apply(&next, caughtUp, file: calledOff(), at: now.addingTimeInterval(10))
    apply(&next, caughtUp, file: calledOff(), at: now.addingTimeInterval(31))
    XCTAssertNil(next.launchID)
  }

  func testANewDateIsKeptWhenTheManifestHadNoTimeAtTheCallOff() {
    let dated = [NextFixture.entry("a", ahead: 600)]
    let undated = [NextFixture.entry("a", ahead: nil)]
    var next = NextFixture.tracking(dated, file: NextFixture.scheduled(ahead: 600))
    apply(&next, undated, file: NextFixture.scheduled(ahead: 600))
    apply(&next, undated, file: calledOff())
    apply(&next, [NextFixture.entry("a", ahead: 7200)], file: calledOff(), at: now.addingTimeInterval(10))
    apply(&next, [NextFixture.entry("a", ahead: 7200)], file: calledOff(), at: now.addingTimeInterval(31))
    XCTAssertEqual(next.launchID, "a")
  }

  func testAChangeBetweenDateOnlyAndAnExactTimeAtTheSameInstantIsFollowed() {
    let day = [NextFixture.entry("a", ahead: 7200, precision: .day)]
    let exact = [NextFixture.entry("a", ahead: 7200, precision: .minute)]
    let planned = now.addingTimeInterval(7200)
    var next = NextFixture.tracking(day)
    XCTAssertEqual(next.state(now: now, calendar: calendar), .dateOnly(planned))
    XCTAssertFalse(next.startsAutomatically(now: now))
    apply(&next, exact, file: nil)
    XCTAssertEqual(next.state(now: now, calendar: calendar), .ticking(remaining: 7200, planned: planned))
    XCTAssertTrue(next.startsAutomatically(now: now))
    apply(&next, day, file: nil)
    XCTAssertEqual(next.state(now: now, calendar: calendar), .dateOnly(planned))
    XCTAssertFalse(next.startsAutomatically(now: now))
  }

  func testADateOnlyItemFromAnEarlierDayIsNotChosenOverOneComingUp() {
    let entries = [
      NextFixture.entry("old", ahead: -13 * 3600, precision: .day), NextFixture.entry("b", ahead: 3600),
    ]
    XCTAssertEqual(NextFixture.tracking(entries).launchID, "b")
    let today = [NextFixture.entry("today", ahead: -3 * 3600, precision: .day), NextFixture.entry("b", ahead: 3600)]
    XCTAssertEqual(NextFixture.tracking(today).launchID, "today")
  }

  func testAFileStampedInTheFutureChangesNothingAndLaterCallOffsStillApply() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    let before = next.state(now: now, calendar: calendar)
    apply(&next, entries, file: calledOff(at: now.addingTimeInterval(86400)))
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(next.state(now: now, calendar: calendar), before)
    let later = now.addingTimeInterval(40)
    apply(&next, entries, file: calledOff(at: later), at: later)
    XCTAssertEqual(next.state(now: later, calendar: calendar), .calledOff)
  }
}
