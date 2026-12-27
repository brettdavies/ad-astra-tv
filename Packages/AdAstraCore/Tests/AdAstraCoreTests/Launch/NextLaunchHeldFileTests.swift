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

  func testATimeTakenOutOfTheListIsKeptForNinetySecondsWhenTheLaunchHasAFileEvenIfItPassesMeanwhile() {
    for ahead in [7200.0, 60] {
      var entry = NextFixture.entry("a", ahead: ahead)
      entry.url = URL(string: "https://catalog.example/a.json")
      var next = NextFixture.tracking([entry])
      (entry.plannedLiftoffAt, entry.plannedPrecision) = (nil, nil)
      for seconds in [0.0, 61, 89] { apply(&next, [entry], file: nil, at: seconds) }
      XCTAssertTrue(next.startsAutomatically(now: at(89)), "\(ahead) s ahead, gone early")
      apply(&next, [entry], file: nil, at: 90)
      XCTAssertFalse(next.startsAutomatically(now: at(90)), "\(ahead) s ahead, kept too long")
    }
  }

  func testATimeTakenOutOfTheListStopsTheClockAtOnceForALaunchWithoutAFile() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 7200)])
    XCTAssertEqual(state(next, at: 0), .ticking(remaining: 7200, planned: at(7200)))
    apply(&next, [NextFixture.entry("a", ahead: nil)], file: nil, at: 60)
    XCTAssertEqual(state(next, at: 60), .none)
    XCTAssertFalse(next.startsAutomatically(now: at(60)))
  }

  func testFarFromLiftoffTheNewerOfTheListAndTheFileSaysTheTimeOrThatThereIsNone() {
    let entries = [NextFixture.entry("a", ahead: 4 * 3600)]
    func shown(fileAge: Double, ahead: Double?) -> NextLaunch.State {
      var file = NextFixture.scheduled(ahead: ahead ?? 0, generatedAge: fileAge, checkedAge: fileAge)
      if ahead == nil { (file.plannedLiftoffAt, file.plannedPrecision) = (nil, nil) }
      return state(NextFixture.tracking(entries, file: file), at: 0)
    }
    XCTAssertEqual(shown(fileAge: 7000, ahead: 7200), .ticking(remaining: 4 * 3600, planned: at(4 * 3600)))
    XCTAssertEqual(shown(fileAge: 2, ahead: 7200), .ticking(remaining: 7200, planned: at(7200)))
    XCTAssertEqual(shown(fileAge: 7000, ahead: nil), .ticking(remaining: 4 * 3600, planned: at(4 * 3600)))
    XCTAssertEqual(shown(fileAge: 2, ahead: nil), .none)
  }

  func testAHoldIsRememberedWithoutItsFileUntilTheListHasANewTime() {
    let entries = [NextFixture.entry("a", ahead: 7200)]
    var next = NextFixture.tracking(entries, file: holding("a", at: now))
    apply(&next, entries, file: nil, at: 3000)
    XCTAssertEqual(state(next, at: 3000), .clockOld(planned: at(7200)))
    apply(&next, [NextFixture.entry("a", ahead: 9000)], file: nil, at: 3060)
    XCTAssertEqual(state(next, at: 3060), .ticking(remaining: 5940, planned: at(9000)))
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
