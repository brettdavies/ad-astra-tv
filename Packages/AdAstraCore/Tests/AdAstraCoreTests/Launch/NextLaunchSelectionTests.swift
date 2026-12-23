@testable import AdAstraCore
import XCTest

final class NextLaunchSelectionTests: XCTestCase {
  func testTheSoonestLaunchWithAPlannedTimeAheadIsChosen() {
    let next = NextFixture.tracking([
      NextFixture.entry("far", ahead: 3 * 86400), NextFixture.entry("soon", ahead: 3600), NextFixture.entry("gone", ahead: -3600), NextFixture.entry("open", ahead: nil),
    ])
    XCTAssertEqual(next.launchID, "soon")
  }

  func testNothingIsChosenWhenNoLaunchHasATimeAhead() {
    let next = NextFixture.tracking([NextFixture.entry("gone", ahead: -3600), NextFixture.entry("open", ahead: nil)])
    XCTAssertNil(next.launchID)
    XCTAssertEqual(next.state(now: NextFixture.now, calendar: NextFixture.calendar()), .none)
    XCTAssertFalse(next.startsAutomatically(now: NextFixture.now))
    XCTAssertNil(NextFixture.tracking([]).buttonText(now: NextFixture.now, calendar: NextFixture.calendar()))
  }

  func testADateOnlyLaunchCanBeChosen() {
    XCTAssertEqual(NextFixture.tracking([NextFixture.entry("day", ahead: 86400, precision: .day)]).launchID, "day")
  }

  func testOnceChosenItStaysChosenEvenWithItsTimePassedOrMissing() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 7200)])
    let later = NextFixture.now.addingTimeInterval(700)
    next.update(
      catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 7200), NextFixture.entry("c", ahead: 100, from: later)], at: later),
      file: nil, now: later, calendar: NextFixture.calendar()
    )
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(next.state(now: later, calendar: NextFixture.calendar()), .passed)
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: nil), NextFixture.entry("b", ahead: 7200)], at: later), file: nil, now: later, calendar: NextFixture.calendar())
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(next.state(now: later, calendar: NextFixture.calendar()), .passed)
  }

  func testItLeavesWhenTheLaunchLeavesTheCatalogAndTheNextOneTakesOver() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 7200)])
    next.update(catalog: NextFixture.catalog([NextFixture.entry("b", ahead: 7200)]), file: nil, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.launchID, "b")
    next.update(catalog: NextFixture.catalog([]), file: nil, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertNil(next.launchID)
  }

  func testItLeavesWhenTheLaunchFileSaysLiftoffHappenedAndDoesNotComeBack() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 7200)])
    let lifted = LaunchFile(id: "a", generatedAt: NextFixture.now, status: .liftedOff, liftoffAt: NextFixture.now)
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 7200)]), file: lifted, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.launchID, "b")
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 7200)]), file: nil, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.launchID, "b")
  }

  func testACalledOffMessageShowsWhileTheFileIsUnderThirtySecondsOldThenTheLaunchLeaves() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 7200)]
    func scrubbed(age: Double) -> (NextLaunch, LaunchFile) {
      var next = NextFixture.tracking(entries)
      let file = LaunchFile(id: "a", generatedAt: NextFixture.now.addingTimeInterval(-age), status: .scrubbed)
      next.update(catalog: NextFixture.catalog(entries), file: file, now: NextFixture.now, calendar: NextFixture.calendar())
      return (next, file)
    }
    let showing = scrubbed(age: 29.9).0
    XCTAssertEqual(showing.launchID, "a")
    XCTAssertEqual(showing.state(now: NextFixture.now, calendar: NextFixture.calendar()), .calledOff)
    XCTAssertEqual(scrubbed(age: 30).0.launchID, "b")
    var (passing, file) = scrubbed(age: 0)
    let soon = NextFixture.now.addingTimeInterval(31)
    XCTAssertEqual(passing.state(now: soon, calendar: NextFixture.calendar()), .none)
    passing.update(catalog: NextFixture.catalog(entries, at: soon), file: file, now: soon, calendar: NextFixture.calendar())
    XCTAssertEqual(passing.launchID, "b")
  }

  func testASlipKeepsTickingAndRemembersWhatItMovedFrom() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    XCTAssertNil(next.movedFrom)
    let slipped = NextFixture.scheduled(ahead: 1800)
    next.update(catalog: NextFixture.catalog(entries), file: slipped, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.movedFrom, NextFixture.now.addingTimeInterval(600))
    XCTAssertEqual(
      next.state(now: NextFixture.now, calendar: NextFixture.calendar()), .ticking(remaining: 1800, planned: NextFixture.now.addingTimeInterval(1800))
    )
    next.update(catalog: NextFixture.catalog(entries), file: NextFixture.scheduled(ahead: 3000), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.movedFrom, NextFixture.now.addingTimeInterval(1800))
    next.update(catalog: NextFixture.catalog(entries), file: NextFixture.scheduled(ahead: 3000), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.movedFrom, NextFixture.now.addingTimeInterval(1800))
  }

  func testTheLaunchFileWinsOverALaggingManifestAndCausesNoFalseSlip() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 600)], file: NextFixture.scheduled(ahead: 600))
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600)]), file: NextFixture.scheduled(ahead: 1800), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.movedFrom, NextFixture.now.addingTimeInterval(600))
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 1800)]), file: NextFixture.scheduled(ahead: 1800), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.movedFrom, NextFixture.now.addingTimeInterval(600))
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 1800)]), file: nil, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.movedFrom, NextFixture.now.addingTimeInterval(600))
  }

  func testAChangeOfLaunchStartsWithNoSlip() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 600)], file: NextFixture.scheduled(ahead: 600))
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600)]), file: NextFixture.scheduled(ahead: 1800), now: NextFixture.now, calendar: NextFixture.calendar())
    next.update(catalog: NextFixture.catalog([NextFixture.entry("b", ahead: 900)]), file: nil, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.launchID, "b")
    XCTAssertNil(next.movedFrom)
  }

  func testItStartsAutomaticallyForAKnownTimeUntilAnHourAfterTheLatestPlannedTime() {
    let next = NextFixture.tracking([NextFixture.entry("a", ahead: 600)])
    let planned = NextFixture.now.addingTimeInterval(600)
    XCTAssertTrue(next.startsAutomatically(now: planned.addingTimeInterval(-3 * 86400)))
    XCTAssertTrue(next.startsAutomatically(now: planned.addingTimeInterval(59 * 60)))
    XCTAssertTrue(next.startsAutomatically(now: planned.addingTimeInterval(3600)))
    XCTAssertFalse(next.startsAutomatically(now: planned.addingTimeInterval(3601)))
    XCTAssertFalse(next.startsAutomatically(now: planned.addingTimeInterval(61 * 60)))
  }

  func testItDoesNotStartAutomaticallyForADateOnly() {
    let next = NextFixture.tracking([NextFixture.entry("a", ahead: 4 * 86400, precision: .day)])
    XCTAssertFalse(next.startsAutomatically(now: NextFixture.now))
  }

  func testItKeepsStartingThroughAHoldAndStopsOnceTheLaunchIsCalledOff() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    let hold = LaunchFile(id: "a", generatedAt: NextFixture.now, status: .holding, clockCheckedAt: NextFixture.now)
    next.update(catalog: NextFixture.catalog(entries), file: hold, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertTrue(next.startsAutomatically(now: NextFixture.now))
    XCTAssertTrue(next.startsAutomatically(now: NextFixture.now.addingTimeInterval(600 + 3600)))
    XCTAssertFalse(next.startsAutomatically(now: NextFixture.now.addingTimeInterval(600 + 3601)))
    let scrubbed = LaunchFile(id: "a", generatedAt: NextFixture.now, status: .scrubbed)
    next.update(catalog: NextFixture.catalog(entries), file: scrubbed, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertFalse(next.startsAutomatically(now: NextFixture.now))
  }

  func testTheStartPromiseFollowsTheLatestSlippedTime() {
    let entries = [NextFixture.entry("a", ahead: 100)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 100))
    XCTAssertTrue(next.startsAutomatically(now: NextFixture.now.addingTimeInterval(3600)))
    XCTAssertFalse(next.startsAutomatically(now: NextFixture.now.addingTimeInterval(3701)))
    next.update(catalog: NextFixture.catalog(entries), file: NextFixture.scheduled(ahead: 7200), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertTrue(next.startsAutomatically(now: NextFixture.now.addingTimeInterval(3701)))
  }

  func testTwoFinishedLaunchesDoNotTakeTurnsBeingChosen() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 700)]
    var next = NextFixture.tracking(entries)
    XCTAssertEqual(next.launchID, "a")
    let done = { (id: String) in LaunchFile(id: id, generatedAt: NextFixture.now, status: .liftedOff, liftoffAt: NextFixture.now) }
    next.update(catalog: NextFixture.catalog(entries), file: done("a"), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.launchID, "b")
    next.update(catalog: NextFixture.catalog(entries), file: done("b"), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertNil(next.launchID)
    next.update(catalog: NextFixture.catalog(entries), file: nil, now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertNil(next.launchID)
  }
}
