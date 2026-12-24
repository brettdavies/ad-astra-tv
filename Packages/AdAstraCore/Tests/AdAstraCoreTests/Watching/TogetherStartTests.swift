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

  func testALaunchWithoutARocketPairsWithNone() {
    XCTAssertNil(pair(Build.ranked([nil, nil, .falcon9, .falcon9])))
    XCTAssertNil(pair(Build.ranked([nil, .falcon9, .falcon9])))
  }

  func testALaunchWithoutARocketIsSkippedAsAPartner() {
    XCTAssertEqual(pair(Build.ranked([.falcon9, nil, .falcon9])), ["v0", "v2"])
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
