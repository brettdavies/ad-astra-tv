@testable import AdAstraCore
import XCTest

final class MonthGroupsYearTests: XCTestCase {
  private typealias Build = NarrowingBuilder

  private let list = [
    Build.broadcast("live", "2026-12-23T15:00:00Z", state: .live),
    Build.broadcast("a", "2026-12-20T18:00:00Z"),
    Build.broadcast("b", "2026-03-02T18:00:00Z"),
    Build.broadcast("c", "2025-12-20T18:00:00Z"),
  ]

  func testByYearEachYearIsOneGroupWithTheYearAsIdAndTitleAndLiveFirst() {
    let groups = MonthGroups.groups(from: list, calendar: Build.calendar(), byYear: true)
    XCTAssertEqual(groups.map(\.id), ["live", "2026", "2025"])
    XCTAssertEqual(groups.map(\.title), ["Live", "2026", "2025"])
    XCTAssertEqual(groups.map { $0.videos.map(\.id) }, [["live"], ["a", "b"], ["c"]])
    XCTAssertEqual(groups.map(\.isLive), [true, false, false])
  }

  func testWithoutTheFlagTheGroupsAreMonthsAsBefore() {
    let groups = MonthGroups.groups(from: list, calendar: Build.calendar())
    XCTAssertEqual(groups.map(\.title), ["Live", "December 2026", "March 2026", "December 2025"])
    XCTAssertEqual(groups.map(\.id), ["live", "2026-12", "2026-03", "2025-12"])
  }

  func testTheYearFollowsTheCalendarsTimeZone() {
    let turn = [Build.broadcast("turn", "2027-01-01T04:00:00Z")]
    XCTAssertEqual(MonthGroups.groups(from: turn, calendar: Build.calendar("America/Chicago"), byYear: true).map(\.title), ["2026"])
    XCTAssertEqual(MonthGroups.groups(from: turn, calendar: Build.calendar("UTC"), byYear: true).map(\.title), ["2027"])
  }
}
