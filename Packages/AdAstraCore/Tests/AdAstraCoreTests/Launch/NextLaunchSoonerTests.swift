@testable import AdAstraCore
import XCTest

final class NextLaunchSoonerTests: XCTestCase {
  private let now = NextFixture.now
  private let calendar = NextFixture.calendar()
  private let day = 86400.0

  private func apply(_ next: inout NextLaunch, _ entries: [LaunchEntry], file: LaunchFile? = nil, at seconds: Double) {
    let moment = now.addingTimeInterval(seconds)
    next.update(catalog: NextFixture.catalog(entries, at: moment), file: file, now: moment, calendar: calendar)
  }

  private func holding(_ id: String) -> LaunchFile {
    LaunchFile(id: id, generatedAt: now, status: .holding, clockCheckedAt: now)
  }

  func testASoonerItemAnnouncedLaterIsChosenWhileTheChosenOneIsMoreThanADayAway() {
    let far = NextFixture.entry("b", ahead: 4 * day)
    var next = NextFixture.tracking([far])
    XCTAssertEqual(next.launchID, "b")
    apply(&next, [far, NextFixture.entry("a", ahead: 2 * day)], at: 10)
    XCTAssertEqual(next.launchID, "a")
  }

  func testAnItemBroughtBackThatIsSoonerIsChosen() {
    let entries = [NextFixture.entry("a", ahead: 2 * day), NextFixture.entry("b", ahead: 4 * day)]
    var next = NextFixture.tracking(entries)
    let ended = LaunchFile(id: "a", generatedAt: now.addingTimeInterval(10), status: .liftedOff, liftoffAt: now)
    apply(&next, entries, file: ended, at: 10)
    XCTAssertEqual(next.launchID, "b")
    let again = NextFixture.scheduled("a", ahead: 2 * day - 20, generatedAge: 0, checkedAge: 0, at: now.addingTimeInterval(20))
    apply(&next, entries, file: again, at: 20)
    XCTAssertEqual(next.launchID, "a")
  }

  func testTheChosenItemStaysWhenItIsNotMoreThanADayAway() {
    let sooner = NextFixture.entry("a", ahead: 3600)
    for (ahead, expected) in [(day - 60, "b"), (day + 1, "b"), (day + 2, "a")] {
      let chosen = NextFixture.entry("b", ahead: ahead)
      var next = NextFixture.tracking([chosen])
      apply(&next, [chosen, sooner], at: 1)
      XCTAssertEqual(next.launchID, expected, "\(ahead)")
    }
  }

  func testTheChoiceDoesNotSwitchBackAndForth() {
    let later = NextFixture.entry("c", ahead: 4 * day)
    var next = NextFixture.tracking([later])
    for seconds in 1 ... 3 {
      apply(&next, [later, NextFixture.entry("x", ahead: 2 * day)], at: Double(seconds))
      XCTAssertEqual(next.launchID, "x")
    }
    for seconds in 4 ... 6 {
      apply(&next, [later, NextFixture.entry("x", ahead: 6 * day)], at: Double(seconds))
      XCTAssertEqual(next.launchID, "c")
    }
  }

  func testAnItemOnHoldOrCalledOffIsNotReplaced() {
    let far = NextFixture.entry("b", ahead: 4 * day)
    let entries = [far, NextFixture.entry("a", ahead: 2 * day)]
    var held = NextFixture.tracking([far], file: holding("b"))
    apply(&held, entries, file: holding("b"), at: 1)
    XCTAssertEqual(held.launchID, "b")
    let calledOff = LaunchFile(id: "b", generatedAt: now, status: .scrubbed)
    var scrubbed = NextFixture.tracking([far], file: calledOff)
    apply(&scrubbed, entries, file: calledOff, at: 1)
    XCTAssertEqual(scrubbed.launchID, "b")
    apply(&scrubbed, entries, file: calledOff, at: 40)
    XCTAssertEqual(scrubbed.launchID, "a")
  }

  func testAHoldThatIsNoLongerFreshDoesNotKeepTheChoice() {
    let far = NextFixture.entry("b", ahead: 4 * day)
    let entries = [far, NextFixture.entry("a", ahead: 2 * day)]
    var next = NextFixture.tracking([far], file: holding("b"))
    apply(&next, entries, file: holding("b"), at: 29)
    XCTAssertEqual(next.launchID, "b")
    apply(&next, entries, file: holding("b"), at: 31)
    XCTAssertEqual(next.launchID, "a")
  }

  func testAnItemMissingFromTheListsTimesIsReplacedOnlyWhenItsFileHasNothingToSay() {
    let entries = [NextFixture.entry("b", ahead: nil), NextFixture.entry("a", ahead: 2 * day)]
    let time = NextFixture.scheduled("b", ahead: 4 * day, at: NextFixture.now.addingTimeInterval(10))
    let calledOff = LaunchFile(id: "b", generatedAt: NextFixture.now.addingTimeInterval(10), status: .scrubbed)
    let held = LaunchFile(id: "b", generatedAt: NextFixture.now.addingTimeInterval(10), status: .holding)
    for (file, expected) in [(nil, "a"), (time, "b"), (calledOff, "b"), (held, "b")] {
      var next = NextFixture.tracking([NextFixture.entry("b", ahead: 4 * day)])
      apply(&next, entries, file: file, at: 10)
      XCTAssertEqual(next.launchID, expected, "\(String(describing: file?.status))")
    }
  }

  func testALaunchCalledOffLongAgoAndLeftWithoutATimeMakesWayForTheNextOne() {
    let before = [NextFixture.entry("a", ahead: 3 * day), NextFixture.entry("b", ahead: 5 * day)]
    let after = [NextFixture.entry("a", ahead: nil), NextFixture.entry("b", ahead: 5 * day)]
    let calledOff = LaunchFile(id: "a", generatedAt: NextFixture.now.addingTimeInterval(60), status: .scrubbed)
    for away in [day + 21600, 3 * day + 7200] {
      var next = NextFixture.tracking(before)
      apply(&next, after, file: calledOff, at: away)
      XCTAssertEqual(next.launchID, "b", "after \(away) s")
    }
  }

  func testADateOnlyItemCountsAsMoreThanADayAwayWhenTheStartOfItsDayIs() {
    let sooner = NextFixture.entry("a", ahead: 3600)
    for (ahead, expected) in [(day, "b"), (2 * day, "a")] {
      let chosen = NextFixture.entry("b", ahead: ahead, precision: .day)
      var next = NextFixture.tracking([chosen])
      apply(&next, [chosen, sooner], at: 1)
      XCTAssertEqual(next.launchID, expected, "\(ahead)")
    }
  }
}
