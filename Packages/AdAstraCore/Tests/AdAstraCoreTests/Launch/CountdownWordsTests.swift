@testable import AdAstraCore
import XCTest

final class CountdownWordsTests: XCTestCase {
  private let now = NextFixture.now
  private let calendar = NextFixture.calendar()
  private let planned = NextFixture.now.addingTimeInterval(7200)
  private let line = "Planned for today at 2:00 PM"

  private func words(_ state: NextLaunch.State, line: String? = nil) -> CountdownWords {
    CountdownWords.make(for: state, plannedLine: line, now: now, calendar: calendar)
  }

  func testTickingShowsTheClockUnderLiftoffIn() {
    let result = words(.ticking(remaining: 7142.5, planned: planned), line: line)
    XCTAssertEqual(
      result,
      CountdownWords(
        heading: "Liftoff in", main: "1:59:03", showsClock: true, detail: line,
        spoken: "Liftoff in 1 hour 59 minutes 3 seconds"
      )
    )
  }

  func testDaysShowTheCountInWordsAndOneDayIsSingular() {
    let four = words(.days(4, planned: planned), line: line)
    XCTAssertEqual(
      four,
      CountdownWords(heading: "Liftoff in", main: "4 days", showsClock: false, detail: line, spoken: "Liftoff in 4 days")
    )
    XCTAssertEqual(words(.days(1, planned: planned)).main, "1 day")
    XCTAssertEqual(words(.days(1, planned: planned)).spoken, "Liftoff in 1 day")
  }

  func testTheTermsReadTMinusAboveTheClockAndTheDays() {
    let words = LaunchWords(usesTerms: true)
    func made(_ state: NextLaunch.State) -> CountdownWords {
      CountdownWords.make(for: state, plannedLine: line, now: now, calendar: calendar, words: words)
    }
    XCTAssertEqual(
      made(.ticking(remaining: 250, planned: planned)),
      CountdownWords(
        heading: "T-minus", main: "4:10", showsClock: true, detail: line, spoken: "T minus 4 minutes 10 seconds"
      )
    )
    XCTAssertEqual(
      made(.days(4, planned: planned)),
      CountdownWords(heading: "T-minus", main: "4 days", showsClock: false, detail: line, spoken: "T minus 4 days")
    )
    XCTAssertEqual(made(.days(1, planned: planned)).spoken, "T minus 1 day")
  }

  func testTheTermsReadLaunchScrubbedAndKeepTheOtherWords() {
    let words = LaunchWords(usesTerms: true)
    func made(_ state: NextLaunch.State) -> CountdownWords {
      CountdownWords.make(for: state, plannedLine: nil, now: now, calendar: calendar, words: words)
    }
    XCTAssertEqual(made(.calledOff).main, "Launch scrubbed")
    XCTAssertEqual(made(.calledOff).spoken, "Launch scrubbed")
    XCTAssertEqual(made(.calledOff).detail, "A new date will show here.")
    XCTAssertEqual(made(.hold).main, "Countdown on hold")
    XCTAssertEqual(made(.comingUp(planned: planned)).main, "Liftoff coming up")
  }

  func testComingUpHasNoHeadingAndNoDigits() {
    XCTAssertEqual(
      words(.comingUp(planned: planned), line: line),
      CountdownWords(heading: nil, main: "Liftoff coming up", showsClock: false, detail: line, spoken: "Liftoff coming up")
    )
  }

  func testHoldAndCalledOffPromiseAnotherAnnouncement() {
    XCTAssertEqual(
      words(.hold),
      CountdownWords(
        heading: nil, main: "Countdown on hold", showsClock: false, detail: "A new time will show here.",
        spoken: "Countdown on hold"
      )
    )
    XCTAssertEqual(
      words(.calledOff),
      CountdownWords(
        heading: nil, main: "Launch called off", showsClock: false, detail: "A new date will show here.",
        spoken: "Launch called off"
      )
    )
  }

  func testADateOnlyLaunchShowsTheDateAndSaysThereIsNoTimeYet() {
    let date = NextFixture.now.addingTimeInterval(2 * 86400)
    let result = words(.dateOnly(date))
    XCTAssertEqual(result.main, "December 25")
    XCTAssertEqual(result.detail, "No time yet.")
    XCTAssertNil(result.heading)
    XCTAssertFalse(result.showsClock)
  }

  func testAnOldClockShowsTheDayAndThePlannedTimeAndNothingTicks() {
    let result = words(.clockOld(planned: planned), line: line)
    XCTAssertEqual(result.main, "Today at 2:00 PM")
    XCTAssertEqual(result.detail, "Planned liftoff")
    XCTAssertNil(result.heading)
    XCTAssertFalse(result.showsClock)
  }

  func testAnOldClockOnAnotherDayNamesTheDay() {
    let tomorrow = NextFixture.now.addingTimeInterval(20 * 3600)
    XCTAssertEqual(words(.clockOld(planned: tomorrow)).main, "December 24 at 8:00 AM")
  }

  func testAPassedTimeAndNoLaunchShowNothing() {
    let empty = CountdownWords(heading: nil, main: nil, showsClock: false, detail: nil, spoken: nil)
    XCTAssertEqual(words(.passed), empty)
    XCTAssertEqual(words(.none), empty)
  }

  func testThePromiseNeedsAKnownTime() {
    XCTAssertEqual(
      CountdownWords.promises(startsAutomatically: true, hasBroadcast: true), ["The livestream starts here automatically."]
    )
    XCTAssertEqual(CountdownWords.promises(startsAutomatically: false, hasBroadcast: true), [])
    XCTAssertEqual(CountdownWords.promises(startsAutomatically: false, hasBroadcast: false), [])
  }

  func testWithNoBroadcastKnownTheMissingBroadcastComesFirst() {
    XCTAssertEqual(
      CountdownWords.promises(startsAutomatically: true, hasBroadcast: false),
      ["No livestream announced yet.", "The livestream starts here automatically."]
    )
  }
}
