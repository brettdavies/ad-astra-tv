@testable import AdAstraCore
import XCTest

final class TogetherStartTests: XCTestCase {
  private typealias Build = TogetherBuilder

  private func pair(_ catalog: Catalog, _ choice: LaunchChoice = LaunchChoice()) -> [String]? {
    TogetherLibrary.readyPair(on: Build.page(catalog, choice), in: catalog).map { [$0.first.id, $0.second.id] }
  }

  private func start(_ catalog: Catalog, _ chosen: [String], _ choice: LaunchChoice = LaunchChoice()) -> [String] {
    Build.ids(TogetherLibrary.start(choices: TogetherChoices(chosen), on: Build.page(catalog, choice), in: catalog))
  }

  func testThePairIsTheNewestLaunchAndTheNextWithTheSameRocket() {
    XCTAssertEqual(pair(Build.ranked([.falcon9, .falcon9, .starship])), ["v0", "v1"])
  }

  func testThePairSkipsLaunchesOfOtherRockets() {
    XCTAssertEqual(pair(Build.ranked([.falcon9, .starship, .falconHeavy, .falcon9])), ["v0", "v3"])
  }

  func testThereIsNoPairWhenNoOtherLaunchHasTheRocket() {
    XCTAssertNil(pair(Build.ranked([.falcon9, .starship, .falconHeavy])))
  }

  func testThereIsNoPairFromOneLaunchOrNone() {
    XCTAssertNil(pair(Build.ranked([.falcon9])))
    XCTAssertNil(pair(Build.ranked([])))
  }

  func testThePairFollowsTheMenus() {
    XCTAssertNil(pair(Build.fleet), "the newest is a Starship launch and the other one is not on the Recent page")
    XCTAssertEqual(pair(Build.fleet, LaunchChoice(rocket: .starship)), ["s1", "s2"])
    XCTAssertEqual(pair(Build.fleet, LaunchChoice(rocket: .falcon9)), ["f1", "f2"])
    XCTAssertNil(pair(Build.fleet, LaunchChoice(site: .land)), "a Falcon 9 and a Falcon Heavy share the site, not the rocket")
  }

  func testAnotherRocketIsNeededOnlyWhenItHasLaunchesForTheSameSiteAndYear() {
    let launches = [
      Build.launch("s", .starship, .tower), Build.launch("h", .falconHeavy, .land),
      Build.launch("f1", .falcon9, .land), Build.launch("f2", .falcon9, .droneShip),
    ]
    let dates = ["s": "2026-12-20", "h": "2025-05-01", "f1": "2026-11-01", "f2": "2024-05-01"]
    let catalog = NarrowingBuilder.catalog(
      launches.map { Build.video("v" + $0.id, "\(dates[$0.id] ?? "")T18:00:00Z", launch: $0.id) }, launches
    )
    func isNeeded(_ rocket: Rocket?, _ site: LandingSite? = nil, _ year: Int? = nil) -> Bool {
      let choice = LaunchChoice(rocket: rocket, site: site, year: year.map { .year($0) })
      return TogetherLibrary.needsAnotherRocket(
        on: Build.page(catalog, choice), in: catalog, calendar: NarrowingBuilder.calendar()
      )
    }

    XCTAssertTrue(isNeeded(.starship))
    XCTAssertTrue(isNeeded(.falcon9, .land), "a Falcon Heavy shares the site")
    XCTAssertTrue(isNeeded(.falcon9, nil, 2026), "a Starship shares the year")
    XCTAssertFalse(isNeeded(.falcon9), "the rocket has two launches")
    XCTAssertFalse(isNeeded(.falcon9, .droneShip), "the site is what leaves one launch")
    XCTAssertFalse(isNeeded(.falcon9, nil, 2024), "the year is what leaves one launch")
    XCTAssertFalse(isNeeded(nil, .tower), "no rocket is chosen")
  }

  func testALaunchWithoutARocketPairsWithNone() {
    XCTAssertNil(pair(Build.ranked([nil, nil, .falcon9, .falcon9])))
    XCTAssertNil(pair(Build.ranked([nil, .falcon9, .falcon9])))
  }

  func testStartPlaysTheChosenOnesInTheOrderChosenFromTwoUp() {
    let catalog = Build.ranked([.falcon9, .falcon9, .starship, .falcon9])
    XCTAssertEqual(start(catalog, ["v2", "v0"]), ["v2", "v0"])
    XCTAssertEqual(start(catalog, ["v3", "v2", "v1", "v0"]), ["v3", "v2", "v1", "v0"])
  }

  func testStartPlaysThePairWithNoneChosen() {
    XCTAssertEqual(start(Build.ranked([.falcon9, .starship, .falcon9]), []), ["v0", "v2"])
  }

  func testStartPlaysNothingWithOneChosen() {
    XCTAssertEqual(start(Build.ranked([.falcon9, .falcon9]), ["v1"]), [])
  }

  func testStartPlaysNothingWithNoneChosenAndNoPair() {
    XCTAssertEqual(start(Build.ranked([.falcon9, .starship]), []), [])
  }

  func testChosenLaunchesOffThePageStillPlay() {
    XCTAssertEqual(start(Build.fleet, ["h1", "f1"], LaunchChoice(rocket: .starship)), ["h1", "f1"])
  }

  func testAChosenIDThatLeftTheCatalogDoesNotPlay() {
    let catalog = Build.ranked([.falcon9, .falcon9, .falcon9])
    XCTAssertEqual(start(catalog, ["v0", "gone", "v2"]), ["v0", "v2"])
    XCTAssertEqual(start(catalog, ["v0", "gone"]), [])
    XCTAssertEqual(start(catalog, ["gone"]), ["v0", "v1"], "with every chosen ID gone, none is chosen")
  }

  func testAChosenLaunchThatLostItsSignOffIsDroppedAndOneThatOnlyLeftTheMenusPageStays() {
    var catalog = Build.ranked([.falcon9, .falcon9, .starship])
    var choices = TogetherChoices(["v0", "v1", "v2"])
    choices.drop(missingFrom: catalog)
    XCTAssertEqual(choices.ids, ["v0", "v1", "v2"])
    XCTAssertEqual(start(catalog, choices.ids, LaunchChoice(rocket: .falcon9)), ["v0", "v1", "v2"])
    catalog.launches[1].isLiftoffSignedOff = false
    choices.drop(missingFrom: catalog)
    XCTAssertEqual(choices.ids, ["v0", "v2"])
  }
}
