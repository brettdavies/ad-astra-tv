@testable import AdAstraCore
import XCTest

final class CountdownFileRulesTests: XCTestCase {
  private let planned = NextFixture.now.addingTimeInterval(86400)

  private func needed(_ state: NextLaunch.State, hasTime: Bool = true, isOpen: Bool = false) -> Bool {
    CountdownFileRules.isNeeded(state: state, manifestHasTime: hasTime, isOpen: isOpen, now: NextFixture.now)
  }

  func testAFarAwayLaunchNeedsNoFileUntilItsCountdownIsOpen() {
    XCTAssertFalse(needed(.days(3, planned: planned)))
    XCTAssertFalse(needed(.dateOnly(planned)))
    XCTAssertFalse(needed(.ticking(remaining: 7200, planned: planned)))
    XCTAssertTrue(needed(.days(3, planned: planned), isOpen: true))
    XCTAssertTrue(needed(.dateOnly(planned), isOpen: true))
    XCTAssertTrue(needed(.ticking(remaining: 7200, planned: planned), isOpen: true))
  }

  func testTheFileIsAskedForAMinuteBeforeTheLastFifteenMinutes() {
    XCTAssertFalse(needed(.ticking(remaining: 961, planned: planned)))
    XCTAssertTrue(needed(.ticking(remaining: 960, planned: planned)))
    XCTAssertTrue(needed(.ticking(remaining: 30, planned: planned)))
  }

  func testEveryOtherStateNeedsTheFile() {
    for state in [
      NextLaunch.State.comingUp(planned: planned), .hold, .calledOff, .passed, .none,
    ] {
      XCTAssertTrue(needed(state), "\(state)")
    }
  }

  func testAnOldClockNeedsTheFileOnlyWhenThePlannedTimeIsNear() {
    let near = NextFixture.now.addingTimeInterval(CountdownFileRules.askAheadSeconds)
    let justPast = near.addingTimeInterval(1)
    XCTAssertTrue(needed(.clockOld(planned: near)))
    XCTAssertTrue(needed(.clockOld(planned: NextFixture.now.addingTimeInterval(-60))))
    XCTAssertFalse(needed(.clockOld(planned: justPast)))
    XCTAssertFalse(needed(.clockOld(planned: planned)))
    XCTAssertTrue(needed(.clockOld(planned: planned), isOpen: true))
    XCTAssertTrue(needed(.clockOld(planned: planned), hasTime: false))
  }

  func testAMissingManifestTimeNeedsTheFileWhateverTheState() {
    XCTAssertTrue(needed(.days(3, planned: planned), hasTime: false))
    XCTAssertTrue(needed(.ticking(remaining: 7200, planned: planned), hasTime: false))
    XCTAssertTrue(needed(.dateOnly(planned), hasTime: false))
  }
}
