@testable import AdAstraCore
import XCTest

final class CountdownAnnouncementsTests: XCTestCase {
  private let planned = NextFixture.now.addingTimeInterval(600)
  private var ticking: NextLaunch.State { .ticking(remaining: 600, planned: planned) }
  private var announcements = CountdownAnnouncements()

  private func say(_ state: NextLaunch.State) -> String? {
    announcements.words(for: state, name: "Flight 16")
  }

  func testTheFirstStateIsOnlyTheStartingPoint() {
    XCTAssertNil(say(.hold))
    XCTAssertNil(say(.hold))
  }

  func testAHoldIsAnnouncedOnceAndRunningAgainOnce() {
    XCTAssertNil(say(ticking))
    XCTAssertEqual(say(.hold), "Flight 16: countdown on hold.")
    XCTAssertNil(say(.hold))
    XCTAssertEqual(say(ticking), "Flight 16: countdown running again.")
    XCTAssertNil(say(ticking))
  }

  func testAnAgingFileDuringAHoldIsNeitherRunningAgainNorANewHold() {
    XCTAssertNil(say(ticking))
    XCTAssertEqual(say(.hold), "Flight 16: countdown on hold.")
    XCTAssertNil(say(.clockOld(planned: planned)))
    XCTAssertNil(say(.hold))
    XCTAssertEqual(say(.comingUp(planned: planned)), "Flight 16: countdown running again.")
  }

  func testACallOffIsAnnouncedOnceAndNewDateIsNotRunningAgain() {
    XCTAssertNil(say(ticking))
    XCTAssertEqual(say(.calledOff), "Flight 16: launch called off.")
    XCTAssertNil(say(.calledOff))
    XCTAssertNil(say(.days(3, planned: planned)))
  }

  func testACallOffIsAnnouncedAsScrubbedWithTheTermsOn() {
    let words = LaunchWords(usesTerms: true)
    XCTAssertNil(announcements.words(for: ticking, name: "Flight 16", words: words))
    XCTAssertEqual(announcements.words(for: .calledOff, name: "Flight 16", words: words), "Flight 16: launch scrubbed.")
    XCTAssertNil(announcements.words(for: .calledOff, name: "Flight 16", words: words))
  }

  func testACallOffAfterAHoldIsAnnouncedAndDoesNotAnnounceRunningAgain() {
    XCTAssertNil(say(ticking))
    XCTAssertEqual(say(.hold), "Flight 16: countdown on hold.")
    XCTAssertEqual(say(.calledOff), "Flight 16: launch called off.")
    XCTAssertNil(say(ticking))
  }

  func testASecondHoldAfterRunningAgainIsAnnounced() {
    XCTAssertNil(say(ticking))
    XCTAssertEqual(say(.hold), "Flight 16: countdown on hold.")
    XCTAssertEqual(say(ticking), "Flight 16: countdown running again.")
    XCTAssertEqual(say(.hold), "Flight 16: countdown on hold.")
  }

  func testAHoldThatEndsInDaysOrAPassedTimeIsHandledAsRunningOrOver() {
    XCTAssertNil(say(ticking))
    XCTAssertEqual(say(.hold), "Flight 16: countdown on hold.")
    XCTAssertEqual(say(.days(2, planned: planned)), "Flight 16: countdown running again.")
    XCTAssertEqual(say(.hold), "Flight 16: countdown on hold.")
    XCTAssertNil(say(.passed))
    XCTAssertNil(say(ticking))
  }
}
