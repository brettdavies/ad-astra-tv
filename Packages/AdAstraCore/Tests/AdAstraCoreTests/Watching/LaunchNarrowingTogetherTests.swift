@testable import AdAstraCore
import XCTest

final class LaunchNarrowingTogetherTests: XCTestCase {
  private typealias Build = TogetherBuilder

  private func ids(_ choice: LaunchChoice = LaunchChoice()) -> [String] {
    Build.ids(Build.page(Build.fleet, choice).videos)
  }

  func testAtRestThePageIsTheOfferedLaunchesCutToRecent() {
    let page = Build.page(Build.fleet)
    XCTAssertEqual(Build.ids(page.videos), ["s1", "f1", "n1", "f2", "f3", "h1"])
    XCTAssertEqual(page.countLabel, "6 launches")
    XCTAssertEqual(page.window, .recent)
    XCTAssertTrue(page.offersRecent)
    XCTAssertFalse(page.groupsByYear)
    XCTAssertEqual(page.choice, LaunchChoice())
  }

  func testARocketListsItsLaunchesOverAllYears() {
    let page = Build.page(Build.fleet, LaunchChoice(rocket: .falcon9))
    XCTAssertEqual(Build.ids(page.videos), ["f1", "f2", "f3", "old"])
    XCTAssertEqual(page.window, .allYears)
    XCTAssertFalse(page.offersRecent)
    XCTAssertEqual(page.countLabel, "4 launches")
    XCTAssertTrue(page.groupsByYear)
  }

  func testASiteListsTheLaunchesSentThere() {
    XCTAssertEqual(ids(LaunchChoice(site: .droneShip)), ["f1", "old"])
    XCTAssertEqual(ids(LaunchChoice(site: .land)), ["f2", "h1"])
    XCTAssertEqual(ids(LaunchChoice(rocket: .falcon9, site: .land)), ["f2"])
  }

  func testAYearListsThatYearAlone() {
    let page = Build.page(Build.fleet, LaunchChoice(year: .year(2025)))
    XCTAssertEqual(Build.ids(page.videos), ["s2"])
    XCTAssertEqual(page.window, .year(2025))
    XCTAssertEqual(page.countLabel, "1 launch")
    XCTAssertFalse(page.groupsByYear)
  }

  func testAllYearsListsEveryOfferedLaunch() {
    XCTAssertEqual(ids(LaunchChoice(year: .allYears)).count, 8)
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
      Build.video("a", launch: "L-a"), Build.video("film", launch: "L-b", kind: .postedVideo),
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

  func testYearHeadingsHoldFromOneHundredLaunchesDown() {
    XCTAssertTrue(Build.page(Build.falconFleet(100), LaunchChoice(rocket: .falcon9)).groupsByYear)
    XCTAssertFalse(Build.page(Build.falconFleet(101), LaunchChoice(rocket: .falcon9)).groupsByYear)
  }

  func testNeitherFilterChangesWhatTheTogetherPageOffers() {
    let off = VideoFilters(showsBroadcasts: false, showsVideos: false)
    XCTAssertEqual(NarrowingBuilder.ids(NarrowingBuilder.page(Build.fleet, filters: off)), [])
    XCTAssertEqual(ids().count, 6)
  }
}
