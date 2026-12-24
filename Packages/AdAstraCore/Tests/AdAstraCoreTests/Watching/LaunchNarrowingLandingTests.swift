@testable import AdAstraCore
import XCTest

final class LaunchNarrowingLandingTests: XCTestCase {
  private typealias Build = TogetherBuilder
  private typealias Land = LandingBuilder

  func testBoostersAreAtRestAndTheListIsCutToRecent() {
    let page = Land.page(.land(.booster))
    XCTAssertEqual(page.kind, .booster)
    XCTAssertEqual(page.kinds, [.booster, .ship])
    XCTAssertEqual(page.restKind, .booster)
    XCTAssertEqual(Build.ids(page.videos), ["b1", "s1", "b2"])
    XCTAssertEqual(page.window, .recent)
    XCTAssertTrue(page.offersRecent)
  }

  func testTheBoosterPageHasTheRocketSiteAndYearMenus() {
    let page = Land.page(.land(.booster))
    XCTAssertEqual(page.rockets, [.falcon9, .falconHeavy, .starship])
    XCTAssertEqual(page.sites, [.droneShip, .land, .tower])
    XCTAssertTrue(page.showsYearMenu)
  }

  func testShipsLeaveOnlyTheKindMenuAndTheYearMenu() {
    let page = Land.page(.land(.ship))
    XCTAssertEqual(page.kind, .ship)
    XCTAssertEqual(page.rockets, [])
    XCTAssertEqual(page.sites, [])
    XCTAssertTrue(page.showsKindMenu)
    XCTAssertTrue(page.showsYearMenu)
  }

  func testShipsShowAllYearsAtRestWithYearHeadings() {
    let page = Land.page(.land(.ship))
    XCTAssertEqual(page.window, .allYears)
    XCTAssertFalse(page.offersRecent)
    XCTAssertEqual(page.restWindow, .allYears)
    XCTAssertEqual(Build.ids(page.videos), ["s1", "s2"])
    XCTAssertEqual(page.years, [2026, 2025])
    XCTAssertTrue(page.groupsByYear)
  }

  func testAYearOfShipsListsThatYearAlone() {
    let page = Land.page(.land(.ship), LaunchChoice(year: .year(2025)))
    XCTAssertEqual(Build.ids(page.videos), ["s2"])
    XCTAssertEqual(page.countLabel, "1 landing")
  }

  func testARocketOrSiteChosenForBoostersIsDroppedForShips() {
    let page = Land.page(.land(.ship), LaunchChoice(rocket: .falcon9, site: .droneShip, year: .recent))
    XCTAssertEqual(page.choice, LaunchChoice())
    XCTAssertEqual(Build.ids(page.videos), ["s1", "s2"])
  }

  func testCountsAreLandingsNotLaunches() {
    XCTAssertEqual(Land.page(.land(.booster)).countLabel, "3 landings")
    XCTAssertEqual(Land.page(.land(.booster), LaunchChoice(year: .allYears)).countLabel, "4 landings")
    XCTAssertEqual(Land.page(.land(.ship)).countLabel, "2 landings")
    XCTAssertEqual(Land.page(.land(.booster), LaunchChoice(rocket: .falconHeavy)).countLabel, "1 landing")
    XCTAssertEqual(Land.page(.launch).countLabel, "4 launches", "Launch Together keeps its words")
  }

  func testARocketNarrowsTheBoosterPageOverAllYears() {
    let page = Land.page(.land(.booster), LaunchChoice(rocket: .falcon9))
    XCTAssertEqual(Build.ids(page.videos), ["b1", "old"])
    XCTAssertEqual(page.window, .allYears)
    XCTAssertEqual(page.countLabel, "2 landings")
  }

  func testNoKindMenuWithBoostersOnly() {
    let page = Land.page(.land(.booster), in: Land.lacking(.ship))
    XCTAssertEqual(page.kinds, [.booster])
    XCTAssertFalse(page.showsKindMenu)
    XCTAssertEqual(page.kind, .booster)
  }

  func testNoKindMenuWithShipsOnlyAndShipsAreAtRest() {
    let page = Land.page(.land(.booster), in: Land.lacking(.booster))
    XCTAssertEqual(page.kinds, [.ship])
    XCTAssertFalse(page.showsKindMenu)
    XCTAssertEqual(page.kind, .ship, "boosters are missing, so ships are at rest")
    XCTAssertEqual(page.restKind, .ship)
    XCTAssertEqual(Build.ids(page.videos), ["s1", "s2"])
  }

  func testLaunchTogetherHasNoKindAndTheMenusItHad() {
    let page = Land.page(.launch)
    XCTAssertNil(page.kind)
    XCTAssertEqual(page.kinds, [])
    XCTAssertFalse(page.showsKindMenu)
    XCTAssertEqual(page.rockets, [.falcon9, .falconHeavy, .starship])
  }

  func testWithNoLandingAnywhereThePageIsEmptyAndStillCountsLandings() {
    var bare = Land.catalog
    for index in bare.launches.indices { bare.launches[index].landings = [] }
    let page = Land.page(.land(.booster), in: bare)
    XCTAssertEqual(page.videos, [])
    XCTAssertEqual(page.countLabel, "0 landings")
    XCTAssertEqual(page.kinds, [])
  }
}
