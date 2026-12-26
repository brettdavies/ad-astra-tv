@testable import AdAstraCore
import XCTest

final class NextLaunchStateTests: XCTestCase {
  func testAboveTwentyFourHoursItCountsCalendarDays() {
    let next = NextFixture.tracking([NextFixture.entry("a", ahead: 4 * 86400 + 7200)])
    XCTAssertEqual(next.state(now: NextFixture.now, calendar: NextFixture.calendar()), .days(4, planned: NextFixture.now.addingTimeInterval(4 * 86400 + 7200)))
    let tomorrow = NextFixture.tracking([NextFixture.entry("a", ahead: 86400)])
    XCTAssertEqual(tomorrow.state(now: NextFixture.now, calendar: NextFixture.calendar()), .days(1, planned: NextFixture.now.addingTimeInterval(86400)))
    let justUnder = NextFixture.tracking([NextFixture.entry("a", ahead: 86399)])
    XCTAssertEqual(
      justUnder.state(now: NextFixture.now, calendar: NextFixture.calendar()), .ticking(remaining: 86399, planned: NextFixture.now.addingTimeInterval(86399))
    )
  }

  func testDaysAreCalendarDaysAcrossAClockChange() {
    let chicago = NextFixture.calendar()
    let now = Fixture.date("2026-03-07T21:00:00Z")
    let planned = Fixture.date("2026-03-10T20:00:00Z")
    XCTAssertEqual(planned.timeIntervalSince(now), 3 * 86400 - 3600)
    var next = NextLaunch()
    let catalog = Catalog(
      generatedAt: now, refreshSeconds: 60, videos: [],
      launches: [LaunchEntry(id: "a", title: "A", plannedLiftoffAt: planned, plannedPrecision: .minute)]
    )
    next.update(catalog: catalog, file: nil, now: now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.state(now: now, calendar: chicago), .days(3, planned: planned))
  }

  func testOnATwentyFiveHourDayTwentyFourHoursAheadStillTicks() {
    let chicago = NextFixture.calendar()
    let now = Fixture.date("2026-11-01T05:30:00Z")
    let planned = now.addingTimeInterval(86400)
    XCTAssertEqual(chicago.dateComponents([.day], from: chicago.startOfDay(for: now), to: chicago.startOfDay(for: planned)).day, 0)
    var next = NextLaunch()
    let catalog = Catalog(
      generatedAt: now, refreshSeconds: 60, videos: [],
      launches: [LaunchEntry(id: "a", title: "A", plannedLiftoffAt: planned, plannedPrecision: .minute)]
    )
    next.update(catalog: catalog, file: nil, now: now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.state(now: now, calendar: chicago), .ticking(remaining: 86400, planned: planned))
  }

  func testWithinADayItTicks() {
    for ahead in [250.0, 21] {
      let next = NextFixture.tracking([NextFixture.entry("a", ahead: ahead)], file: NextFixture.scheduled(ahead: ahead))
      XCTAssertEqual(
        next.state(now: NextFixture.now, calendar: NextFixture.calendar()),
        .ticking(remaining: ahead, planned: NextFixture.now.addingTimeInterval(ahead))
      )
    }
  }

  func testInTheLastTwentySecondsItIsComingUp() {
    let planned = NextFixture.now.addingTimeInterval(100)
    for ahead in [20.0, 0] {
      var next = NextFixture.tracking([NextFixture.entry("a", ahead: 100)])
      let at = planned.addingTimeInterval(-ahead)
      next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 100)], at: at), file: NextFixture.scheduled(ahead: ahead, at: at), now: at, calendar: NextFixture.calendar())
      XCTAssertEqual(next.state(now: at, calendar: NextFixture.calendar()), .comingUp(planned: planned), "\(ahead)")
    }
  }

  func testAPlannedTimeThatPassedShowsNothingButTheName() {
    var next = NextFixture.tracking([NextFixture.entry("a", ahead: 100)], file: NextFixture.scheduled(ahead: 100))
    let later = NextFixture.now.addingTimeInterval(101)
    next.update(catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 100)], at: later), file: NextFixture.scheduled(ahead: 100), now: later, calendar: NextFixture.calendar())
    XCTAssertEqual(next.state(now: later, calendar: NextFixture.calendar()), .passed)
  }

  func testInTheLastFifteenMinutesTheLaunchFileMustBeUnderThirtySecondsOld() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    let calendar = NextFixture.calendar()
    let ticking = NextLaunch.State.ticking(remaining: 600, planned: NextFixture.now.addingTimeInterval(600))
    let clockOld = NextLaunch.State.clockOld(planned: NextFixture.now.addingTimeInterval(600))
    XCTAssertEqual(NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600, generatedAge: 29.9)).state(now: NextFixture.now, calendar: calendar), ticking)
    XCTAssertEqual(NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600, generatedAge: 30)).state(now: NextFixture.now, calendar: calendar), clockOld)
    XCTAssertEqual(NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600, checkedAge: 29.9)).state(now: NextFixture.now, calendar: calendar), ticking)
    XCTAssertEqual(NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600, checkedAge: 30)).state(now: NextFixture.now, calendar: calendar), clockOld)
    XCTAssertEqual(NextFixture.tracking(entries).state(now: NextFixture.now, calendar: calendar), clockOld)
  }

  func testFarFromLiftoffNoLaunchFileIsNeeded() {
    let entries = [NextFixture.entry("a", ahead: 901)]
    XCTAssertEqual(
      NextFixture.tracking(entries).state(now: NextFixture.now, calendar: NextFixture.calendar()),
      .ticking(remaining: 901, planned: NextFixture.now.addingTimeInterval(901))
    )
    let near = [NextFixture.entry("a", ahead: 900)]
    XCTAssertEqual(NextFixture.tracking(near).state(now: NextFixture.now, calendar: NextFixture.calendar()), .clockOld(planned: NextFixture.now.addingTimeInterval(900)))
  }

  func testFarFromLiftoffTheManifestMustBeUnderThreeHoursOldAndTheClockKeepsAgingBetweenUpdates() {
    let entries = [NextFixture.entry("a", ahead: 6 * 3600)]
    let calendar = NextFixture.calendar()
    XCTAssertEqual(
      NextFixture.tracking(entries, age: 10799.9).state(now: NextFixture.now, calendar: calendar),
      .ticking(remaining: 6 * 3600, planned: NextFixture.now.addingTimeInterval(6 * 3600))
    )
    XCTAssertEqual(
      NextFixture.tracking(entries, age: 10800).state(now: NextFixture.now, calendar: calendar), .clockOld(planned: NextFixture.now.addingTimeInterval(6 * 3600))
    )
    let fresh = NextFixture.tracking(entries, age: 0)
    guard case let .ticking(remaining, _) = fresh.state(now: NextFixture.now.addingTimeInterval(10799.9), calendar: calendar) else {
      return XCTFail("not ticking at 10,799.9 s")
    }
    XCTAssertEqual(remaining, 10800.1, accuracy: 0.001)
    XCTAssertEqual(
      fresh.state(now: NextFixture.now.addingTimeInterval(10800), calendar: calendar), .clockOld(planned: NextFixture.now.addingTimeInterval(6 * 3600))
    )
  }

  func testInTheLastFifteenMinutesAnOldManifestDoesNotStopAFreshLaunchFile() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    let next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600), age: 4 * 3600)
    XCTAssertEqual(
      next.state(now: NextFixture.now, calendar: NextFixture.calendar()),
      .ticking(remaining: 600, planned: NextFixture.now.addingTimeInterval(600))
    )
  }

  func testAHoldReplacesTheClockWithWordsWhileItsClockIsFresh() {
    let entries = [NextFixture.entry("a", ahead: 600)]
    var next = NextFixture.tracking(entries, file: NextFixture.scheduled(ahead: 600))
    func hold(checkedAge: Double) -> LaunchFile {
      LaunchFile(
        id: "a", generatedAt: NextFixture.now, status: .holding, clockCheckedAt: NextFixture.now.addingTimeInterval(-checkedAge)
      )
    }
    next.update(catalog: NextFixture.catalog(entries), file: hold(checkedAge: 29.9), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.state(now: NextFixture.now, calendar: NextFixture.calendar()), .hold)
    next.update(catalog: NextFixture.catalog(entries), file: hold(checkedAge: 30), now: NextFixture.now, calendar: NextFixture.calendar())
    XCTAssertEqual(next.state(now: NextFixture.now, calendar: NextFixture.calendar()), .clockOld(planned: NextFixture.now.addingTimeInterval(600)))
  }

  func testADateOnlyLaunchShowsItsDateUntilTheViewersDayEnds() {
    let entries = [NextFixture.entry("day", ahead: 4 * 86400, precision: .day)]
    let next = NextFixture.tracking(entries)
    let planned = NextFixture.now.addingTimeInterval(4 * 86400)
    XCTAssertEqual(next.state(now: NextFixture.now, calendar: NextFixture.calendar()), .dateOnly(planned))
    var later = next
    let after = planned.addingTimeInterval(1)
    later.update(catalog: NextFixture.catalog(entries, at: after), file: nil, now: after, calendar: NextFixture.calendar())
    XCTAssertEqual(later.state(now: after, calendar: NextFixture.calendar()), .dateOnly(planned))
    let nextDay = planned.addingTimeInterval(12 * 3600)
    later.update(catalog: NextFixture.catalog(entries, at: nextDay), file: nil, now: nextDay, calendar: NextFixture.calendar())
    XCTAssertEqual(later.state(now: nextDay, calendar: NextFixture.calendar()), .passed)
  }

  func testAManifestDatedMoreThanThirtySecondsAheadIsNotTrusted() {
    let entries = [NextFixture.entry("a", ahead: 7200)]
    let calendar = NextFixture.calendar()
    let planned = NextFixture.now.addingTimeInterval(7200)
    XCTAssertEqual(
      NextFixture.tracking(entries, age: -30).state(now: NextFixture.now, calendar: calendar),
      .ticking(remaining: 7200, planned: planned)
    )
    XCTAssertEqual(
      NextFixture.tracking(entries, age: -31).state(now: NextFixture.now, calendar: calendar), .clockOld(planned: planned)
    )
  }
}
