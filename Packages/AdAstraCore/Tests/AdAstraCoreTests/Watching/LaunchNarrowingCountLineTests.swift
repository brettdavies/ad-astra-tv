@testable import AdAstraCore
import XCTest

final class LaunchNarrowingCountLineTests: XCTestCase {
  private typealias Build = NarrowingBuilder

  private func line(_ catalog: Catalog, _ choice: LaunchChoice = LaunchChoice()) -> String {
    Build.page(catalog, choice).countLine
  }

  func testThePageCountsLivestreams() {
    XCTAssertEqual(line(Build.fleet()), "7 recent livestreams")
  }

  func testAYearMenuOffRecentDoesNotSayRecent() {
    let choice = LaunchChoice(year: .allYears)

    XCTAssertEqual(line(Build.fleet(), choice), "9 livestreams")
  }

  func testOneIsSingular() {
    XCTAssertEqual(line(Build.catalog([Build.broadcast("a", "2026-12-20T18:00:00Z")])), "1 livestream")
  }

  func testARocketOrSiteCountsLaunches() {
    XCTAssertEqual(line(Build.fleet(), LaunchChoice(rocket: .falconHeavy)), "1 launch")
    XCTAssertEqual(line(Build.fleet(), LaunchChoice(rocket: .falcon9)), "4 launches")
  }

  func testTheModePagesKeepTheirCounts() {
    let page = LaunchNarrowing.togetherPage(
      in: Build.fleet(), choice: LaunchChoice(), now: Build.now, calendar: Build.calendar()
    )

    XCTAssertEqual(page.countLine, page.countLabel)
  }
}
