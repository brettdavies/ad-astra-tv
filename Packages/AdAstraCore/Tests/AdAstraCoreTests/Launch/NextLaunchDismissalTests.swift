@testable import AdAstraCore
import XCTest

final class NextLaunchDismissalTests: XCTestCase {
  private let now = NextFixture.now
  private let calendar = NextFixture.calendar()

  private func at(_ seconds: Double) -> Date { now.addingTimeInterval(seconds) }

  private func file(_ status: LaunchStatus, _ id: String = "a", at date: Date, planned: Date? = nil) -> LaunchFile {
    LaunchFile(
      id: id, generatedAt: date, status: status, plannedLiftoffAt: planned,
      plannedPrecision: planned == nil ? nil : .minute, liftoffAt: status == .liftedOff ? date : nil,
      clockCheckedAt: status == .holding ? date : nil
    )
  }

  private func apply(_ next: inout NextLaunch, _ entries: [LaunchEntry], file: LaunchFile?, at date: Date? = nil) {
    let moment = date ?? now
    next.update(catalog: NextFixture.catalog(entries, at: moment), file: file, now: moment, calendar: calendar)
  }

  private func state(_ next: NextLaunch, at seconds: Double) -> NextLaunch.State {
    next.state(now: at(seconds), calendar: calendar)
  }

  func testANewerHoldingFileBringsBackAnItemThatLiftedOff() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries)
    apply(&next, entries, file: file(.liftedOff, at: at(10)), at: at(10))
    XCTAssertNil(next.launchID)
    apply(&next, entries, file: file(.holding, at: at(20)), at: at(20))
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(state(next, at: 20), .hold)
  }

  func testANewerScheduledFileForAnItemThatIsNotChosenBringsItBackWhenTheChosenOneEnds() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 900)]
    var next = NextFixture.tracking(entries)
    apply(&next, entries, file: file(.liftedOff, "a", at: at(10)), at: at(10))
    XCTAssertEqual(next.launchID, "b")
    let again = NextFixture.scheduled("a", ahead: 580, generatedAge: 0, checkedAge: 0, at: at(20))
    apply(&next, entries, file: again, at: at(20))
    XCTAssertEqual(next.launchID, "b")
    apply(&next, entries, file: file(.liftedOff, "b", at: at(30)), at: at(30))
    XCTAssertEqual(next.launchID, "a")
  }

  func testAnEndingFileStampedSlightlyAheadIsNotAcceptedAgainAfterANewDate() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    let moved = [NextFixture.entry("a", ahead: 7200)]
    let ended = file(.liftedOff, at: at(12))
    var next = NextFixture.tracking(entries)
    apply(&next, entries, file: ended, at: at(10))
    XCTAssertNil(next.launchID)
    apply(&next, moved, file: ended, at: at(20))
    apply(&next, moved, file: ended, at: at(21))
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(state(next, at: 21), .ticking(remaining: 7179, planned: at(7200)))
  }

  func testACalledOffItemThatLeavesTheCatalogForOneRefreshStaysCalledOff() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    apply(&next, entries, file: file(.scrubbed, at: at(5)), at: at(5))
    XCTAssertEqual(state(next, at: 5), .calledOff)
    apply(&next, [], file: file(.scrubbed, at: at(5)), at: at(10))
    apply(&next, entries, file: nil, at: at(15))
    XCTAssertNil(next.launchID)
    XCTAssertFalse(next.startsAutomatically(now: at(15)))
  }

  func testACalledOffItemStaysCalledOffAfterBeingMissingForSeveralRefreshes() {
    let entries = [NextFixture.entry("a", ahead: 36000)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 36000))
    apply(&next, entries, file: file(.scrubbed, at: at(5)), at: at(5))
    apply(&next, [], file: nil, at: at(10))
    apply(&next, [], file: nil, at: at(3600))
    apply(&next, entries, file: nil, at: at(7200))
    XCTAssertNil(next.launchID)
  }

  func testEveryEarlierTimeStaysDismissedWhenTheManifestLagsBehindSeveralSlips() {
    let lagging = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(lagging, file: NextFixture.scheduled(ahead: 600))
    apply(&next, lagging, file: NextFixture.scheduled(ahead: 1800))
    apply(&next, lagging, file: NextFixture.scheduled(ahead: 3000))
    apply(&next, lagging, file: file(.scrubbed, at: now))
    apply(&next, lagging, file: file(.scrubbed, at: now), at: at(31))
    XCTAssertNil(next.launchID)
    apply(&next, [NextFixture.entry("a", ahead: 1800)], file: nil, at: at(31))
    XCTAssertNil(next.launchID)
  }

  func testTheTimeInAFileThatSaysLiftedOffStaysDismissed() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries)
    apply(&next, entries, file: file(.liftedOff, at: now, planned: at(1800)))
    XCTAssertNil(next.launchID)
    apply(&next, [NextFixture.entry("a", ahead: 1800)], file: nil, at: at(5))
    XCTAssertNil(next.launchID)
  }

  func testTheTimeInAFileThatSaysCalledOffStaysDismissed() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    let called = file(.scrubbed, at: now, planned: at(1800))
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    apply(&next, entries, file: called)
    apply(&next, entries, file: called, at: at(31))
    XCTAssertNil(next.launchID)
    apply(&next, [NextFixture.entry("a", ahead: 1800)], file: nil, at: at(31))
    XCTAssertNil(next.launchID)
  }

  func testAnOlderOrEquallyStampedScheduledFileDoesNotUndoACallOff() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    apply(&next, entries, file: file(.scrubbed, at: at(10)), at: at(10))
    for stamp in [5.0, 10.0] {
      let stale = NextFixture.scheduled(ahead: 588, generatedAge: 12 - stamp, checkedAge: 0, at: at(12))
      apply(&next, entries, file: stale, at: at(12))
      XCTAssertEqual(state(next, at: 12), .calledOff, "stamp \(stamp)")
    }
  }

  func testAScheduledFileOlderThanTheEndingDoesNotReplaceTheNewDate() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    let moved = [NextFixture.entry("a", ahead: 7200)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    apply(&next, entries, file: file(.liftedOff, at: at(10)), at: at(10))
    XCTAssertNil(next.launchID)
    let old = NextFixture.scheduled(ahead: 580, generatedAge: 15, checkedAge: 15, at: at(20))
    apply(&next, moved, file: old, at: at(20))
    XCTAssertEqual(next.launchID, "a")
    XCTAssertEqual(state(next, at: 20), .ticking(remaining: 7180, planned: at(7200)))
  }

  func testAnOldEndingFileDoesNotReplaceAHeldCallOffAfterANewDate() {
    let first = [NextFixture.entry("a", ahead: 600)]
    let second = [NextFixture.entry("a", ahead: 7200)]
    let old = file(.scrubbed, at: at(1))
    var next = NextFixture.tracking(first, file: NextFixture.scheduled(ahead: 600))
    apply(&next, first, file: old, at: at(1))
    apply(&next, first, file: old, at: at(40))
    XCTAssertNil(next.launchID)
    apply(&next, second, file: file(.scrubbed, at: at(50)), at: at(50))
    XCTAssertEqual(state(next, at: 50), .calledOff)
    apply(&next, second, file: old, at: at(55))
    XCTAssertEqual(state(next, at: 55), .calledOff)
  }

  func testALiftOffAfterACallOffKeepsADateThatArrivedInBetweenDismissed() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    let moved = [NextFixture.entry("a", ahead: 4000)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    apply(&next, entries, file: file(.scrubbed, at: at(1)), at: at(1))
    apply(&next, moved, file: file(.scrubbed, at: at(1)), at: at(2))
    apply(&next, moved, file: file(.liftedOff, at: at(3)), at: at(3))
    XCTAssertNil(next.launchID)
    apply(&next, moved, file: file(.liftedOff, at: at(3)), at: at(4))
    XCTAssertNil(next.launchID)
  }

  func testAnEndingFileOlderThanADayDoesNotEndAnItemThatCameBackWithANewDate() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    let old = file(.scrubbed, at: at(1))
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    apply(&next, entries, file: old, at: at(1))
    apply(&next, entries, file: old, at: at(90000))
    apply(&next, [], file: old, at: at(90010))
    let back = [NextFixture.entry("a", ahead: 93000)]
    apply(&next, back, file: old, at: at(90020))
    apply(&next, back, file: old, at: at(90021))
    XCTAssertEqual(next.launchID, "a")
  }

  func testAnEndingFileSeenWhileAnotherItemIsChosenIsNotAppliedAgainAfterANewDate() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 900)]
    let moved = [NextFixture.entry("a", ahead: 4000), NextFixture.entry("b", ahead: 900)]
    var next = NextFixture.tracking(entries)
    apply(&next, entries, file: file(.liftedOff, "a", at: at(10)), at: at(10))
    XCTAssertEqual(next.launchID, "b")
    let refreshed = file(.liftedOff, "a", at: at(20))
    apply(&next, entries, file: refreshed, at: at(20))
    apply(&next, entries, file: file(.liftedOff, "b", at: at(30)), at: at(30))
    XCTAssertNil(next.launchID)
    apply(&next, moved, file: refreshed, at: at(40))
    apply(&next, moved, file: refreshed, at: at(41))
    XCTAssertEqual(next.launchID, "a")
  }

  func testAnOldEndingFileStillEndsTheChosenItemWhenItWasWrittenAfterItsPlannedTime() {
    let before = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 345_600)]
    let woke = [NextFixture.entry("a", ahead: nil), NextFixture.entry("b", ahead: 345_600)]
    var next = NextFixture.tracking(before, file: NextFixture.scheduled(ahead: 600))
    XCTAssertEqual(next.launchID, "a")
    apply(&next, woke, file: file(.liftedOff, at: at(7200)), at: at(180_000))
    XCTAssertEqual(next.launchID, "b")
  }

  func testASlipSeenWhileAnotherItemIsChosenStaysDismissedAfterTheItemIsCalledOff() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 900)]
    var next = NextFixture.tracking(entries)
    apply(&next, entries, file: file(.liftedOff, "a", at: at(10)), at: at(10))
    XCTAssertEqual(next.launchID, "b")
    let slipped = NextFixture.scheduled("a", ahead: 2980, generatedAge: 0, checkedAge: 0, at: at(20))
    apply(&next, entries, file: slipped, at: at(20))
    apply(&next, entries, file: file(.scrubbed, "a", at: at(30)), at: at(30))
    apply(&next, entries, file: file(.liftedOff, "b", at: at(40)), at: at(40))
    XCTAssertNil(next.launchID)
    apply(&next, [NextFixture.entry("a", ahead: 3000), NextFixture.entry("b", ahead: 900)], file: nil, at: at(50))
    XCTAssertNil(next.launchID)
  }
}
