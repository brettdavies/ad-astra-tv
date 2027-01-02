@testable import AdAstraCore
import XCTest

final class LaunchNarrowingTogetherTests: XCTestCase {
  private typealias Build = TogetherBuilder

  func testAtRestThePageIsEveryOfferedLaunchAlsoWhenAYearHasJustBegun() {
    for time in [NarrowingBuilder.now, ManifestBuilder.date("2027-01-01T18:00:00Z")] {
      let page = Build.page(Build.fleet, at: time)
      XCTAssertEqual(page.countLabel, "8 launches")
      XCTAssertEqual(page.window, .allYears)
      XCTAssertEqual(page.restWindow, .allYears)
    }
  }

  func testRecentIsStillAChoice() {
    let page = Build.page(Build.fleet, LaunchChoice(year: .recent))
    XCTAssertEqual(Build.ids(page.videos), ["s1", "f1", "n1", "f2", "f3", "h1"])
    XCTAssertEqual(page.countLabel, "6 launches")
    XCTAssertEqual(page.window, .recent)
    XCTAssertFalse(page.groupsByYear)
    XCTAssertEqual(page.choice, LaunchChoice(year: .recent))
  }

  func testARocketListsItsLaunchesOverAllYears() {
    let page = Build.page(Build.fleet, LaunchChoice(rocket: .falcon9))
    XCTAssertEqual(Build.ids(page.videos), ["f1", "f2", "f3", "old"])
    XCTAssertEqual(page.window, .allYears)
    XCTAssertFalse(page.offersRecent)
    XCTAssertEqual(page.countLabel, "4 launches")
    XCTAssertTrue(page.groupsByYear)
  }

  func testAYearListsThatYearAlone() {
    let page = Build.page(Build.fleet, LaunchChoice(year: .year(2025)))
    XCTAssertEqual(Build.ids(page.videos), ["s2"])
    XCTAssertEqual(page.window, .year(2025))
    XCTAssertEqual(page.countLabel, "1 launch")
    XCTAssertFalse(page.groupsByYear)
  }

  func testARocketThatNeverUsedTheSiteDropsTheSite() {
    let page = Build.page(Build.fleet, LaunchChoice(rocket: .falconHeavy, site: .droneShip))
    XCTAssertEqual(Build.ids(page.videos), ["h1"])
    XCTAssertEqual(page.choice, LaunchChoice(rocket: .falconHeavy))
    XCTAssertEqual(page.sites, [.land])
  }

  func testTheMenusOfferOnlyWhatTheOfferedLaunchesHave() {
    let launches = [Build.launch("L-a", .falcon9, .land), Build.launch("L-b", .starship, .tower)]
    let videos = [
      Build.video("a", launch: "L-a"),
      Build.video("live", launch: "L-b", state: .live),
    ]
    let page = Build.page(NarrowingBuilder.catalog(videos, launches))
    XCTAssertEqual(page.rockets, [.falcon9])
    XCTAssertEqual(page.sites, [.land])
    XCTAssertEqual(page.choice, LaunchChoice())
    XCTAssertEqual(Build.page(NarrowingBuilder.catalog(videos, launches), LaunchChoice(rocket: .starship)).choice, LaunchChoice())
  }

  func testTheFleetMenus() {
    let page = Build.page(Build.fleet)
    XCTAssertEqual(page.rockets, [.falcon9, .falconHeavy, .starship])
    XCTAssertEqual(page.sites, [.droneShip, .land, .tower])
    XCTAssertEqual(page.years, [2026, 2025, 2024])
    XCTAssertTrue(page.showsYearMenu)
  }

  func testTheYearMenuLeavesWithOneYear() {
    XCTAssertFalse(Build.page(Build.ranked([.falcon9, .starship])).showsYearMenu)
  }

  func testTheCountIsOneLaunchAndThenMore() {
    XCTAssertEqual(Build.page(Build.ranked([.falcon9])).countLabel, "1 launch")
    XCTAssertEqual(Build.page(Build.ranked([.falcon9, .falcon9])).countLabel, "2 launches")
    XCTAssertEqual(Build.page(NarrowingBuilder.catalog([])).countLabel, "0 launches")
  }
}
