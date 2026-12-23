@testable import AdAstraCore
import XCTest

final class CountdownFileRulesTests: XCTestCase {
  private let planned = NextFixture.now.addingTimeInterval(86400)

  private func needed(_ state: NextLaunch.State, hasTime: Bool = true, isOpen: Bool = false) -> Bool {
    CountdownFileRules.isNeeded(state: state, manifestHasTime: hasTime, isOpen: isOpen)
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
      NextLaunch.State.comingUp(planned: planned), .hold, .calledOff, .clockOld(planned: planned), .passed, .none,
    ] {
      XCTAssertTrue(needed(state), "\(state)")
    }
  }

  func testAMissingManifestTimeNeedsTheFileWhateverTheState() {
    XCTAssertTrue(needed(.days(3, planned: planned), hasTime: false))
    XCTAssertTrue(needed(.ticking(remaining: 7200, planned: planned), hasTime: false))
    XCTAssertTrue(needed(.dateOnly(planned), hasTime: false))
  }
}
