@testable import AdAstraCore
import XCTest

final class NextLaunchHeldFileTests: XCTestCase {
  private let now = NextFixture.now
  private let calendar = NextFixture.calendar()

  private func at(_ seconds: Double) -> Date { now.addingTimeInterval(seconds) }

  private func holding(_ id: String, at date: Date) -> LaunchFile {
    LaunchFile(id: id, generatedAt: date, status: .holding, clockCheckedAt: date)
  }

  private func apply(_ next: inout NextLaunch, _ entries: [LaunchEntry], file: LaunchFile?, at seconds: Double) {
    let moment = at(seconds)
    next.update(catalog: NextFixture.catalog(entries, at: moment), file: file, now: moment, calendar: calendar)
  }

  private func state(_ next: NextLaunch, at seconds: Double) -> NextLaunch.State {
    next.state(now: at(seconds), calendar: calendar)
  }

  func testAHoldStaysWhileAnotherItemsFileArrivesAndThenAgesOut() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 3000)]
    var next = NextFixture.tracking(entries, file: holding("a", at: now))
    XCTAssertEqual(state(next, at: 0), .hold)
    apply(&next, entries, file: NextFixture.scheduled("b", ahead: 2990, generatedAge: 0, checkedAge: 0, at: at(10)), at: 10)
    XCTAssertEqual(state(next, at: 10), .hold)
    apply(&next, entries, file: NextFixture.scheduled("b", ahead: 2960, generatedAge: 0, checkedAge: 0, at: at(40)), at: 40)
    XCTAssertEqual(state(next, at: 40), .clockOld(planned: at(600)))
  }

  func testAChosenItemWhoseOwnFileStopsComingGoesToClockOldWhileAnotherItemsFilesKeepComing() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 3000)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled("a", ahead: 600))
    XCTAssertEqual(state(next, at: 0), .ticking(remaining: 600, planned: at(600)))
    for seconds in [10.0, 20.0, 30.0, 40.0] {
      let other = NextFixture.scheduled("b", ahead: 3000 - seconds, generatedAge: 0, checkedAge: 0, at: at(seconds))
      apply(&next, entries, file: other, at: seconds)
    }
    XCTAssertEqual(state(next, at: 40), .clockOld(planned: at(600)))
  }

  func testAFileHeldForOneItemIsNeverUsedForTheNextOne() {
    let entries = [NextFixture.entry("a", ahead: 600), NextFixture.entry("b", ahead: 3000)]
    let held = holding("a", at: now)
    var next = NextFixture.tracking(entries, file: held)
    XCTAssertEqual(state(next, at: 0), .hold)
    apply(&next, [NextFixture.entry("b", ahead: 3000)], file: held, at: 5)
    XCTAssertEqual(next.launchID, "b")
    XCTAssertEqual(state(next, at: 5), .ticking(remaining: 2995, planned: at(3000)))
  }
}
