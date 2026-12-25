@testable import AdAstraCore
import XCTest

final class TogetherLandingLibraryTests: XCTestCase {
  private typealias Build = TogetherBuilder
  private typealias Land = LandingBuilder

  private func offered(_ mode: TogetherMode, in catalog: Catalog = Land.catalog) -> [String] {
    Build.ids(TogetherLibrary.videos(in: catalog, mode: mode))
  }

  func testBoostersOfferTheLaunchesWhoseEntryNamesABoosterLanding() {
    XCTAssertEqual(offered(.land(.booster)), ["b1", "s1", "b2", "old"])
  }

  func testShipsOfferTheLaunchesWhoseEntryNamesAShipLanding() {
    XCTAssertEqual(offered(.land(.ship)), ["s1", "s2"])
  }

  func testALaunchWithBothKindsIsOfferedUnderEach() {
    XCTAssertTrue(offered(.land(.booster)).contains("s1"))
    XCTAssertTrue(offered(.land(.ship)).contains("s1"))
  }

  func testLaunchTogetherStillOffersEveryLaunchWhateverItsEntryNames() {
    XCTAssertEqual(offered(.launch), ["b1", "s1", "bare", "b2", "s2", "old"])
    XCTAssertEqual(Build.ids(TogetherLibrary.videos(in: Land.catalog)), offered(.launch))
  }

  func testWhereNoEntryHasTheFieldNoLandingModeOffersAnything() {
    var bare = Land.catalog
    for index in bare.launches.indices { bare.launches[index].landings = [] }
    XCTAssertEqual(offered(.land(.booster), in: bare), [])
    XCTAssertEqual(offered(.land(.ship), in: bare), [])
    XCTAssertEqual(TogetherLibrary.kinds(in: bare), [])
    XCTAssertFalse(TogetherLibrary.offersLanding(in: bare))
    XCTAssertEqual(offered(.launch, in: bare).count, 6, "Launch Together needs no field")
  }

  func testAKindIsOfferedOnlyForALaunchThatCanStartAtAll() {
    var catalog = Land.catalog
    catalog.launches[0].isLiftoffSignedOff = false
    catalog.launches[4].url = nil
    XCTAssertEqual(offered(.land(.booster), in: catalog), ["s1", "b2", "old"])
    XCTAssertEqual(offered(.land(.ship), in: catalog), ["s1"])
  }

  func testTheKindsAreThoseWithALaunchAndBoostersComeFirst() {
    XCTAssertEqual(TogetherLibrary.kinds(in: Land.catalog), [.booster, .ship])
    XCTAssertEqual(TogetherLibrary.kinds(in: Land.lacking(.booster)), [.ship])
    XCTAssertEqual(TogetherLibrary.kinds(in: Land.lacking(.ship)), [.booster])
  }

  func testTheCardNeedsTwoLaunchesThatShareAKind() {
    XCTAssertTrue(TogetherLibrary.offersLanding(in: Land.catalog))
    var apart = Land.catalog
    apart.launches = [
      Land.launch("a", .falcon9, landings: ["Booster Landing"]), Land.launch("b", .starship, landings: ["Ship Catch"]),
    ]
    apart.videos = [Build.video("a", launch: "a"), Build.video("b", launch: "b")]
    XCTAssertFalse(TogetherLibrary.offersLanding(in: apart), "one booster and one ship share nothing")
    XCTAssertTrue(TogetherLibrary.offersLanding(in: Land.lacking(.ship)))
  }

  func testTheCardIsMissingWithASingleLaunch() {
    var single = Land.catalog
    single.launches = [Land.launch("a", .falcon9, landings: ["Booster Landing"]), Land.launch("bare", .falcon9)]
    single.videos = [Build.video("a", launch: "a"), Build.video("bare", launch: "bare")]
    XCTAssertFalse(TogetherLibrary.offersLanding(in: single))
  }

  private func pair(_ mode: TogetherMode, _ choice: LaunchChoice = LaunchChoice()) -> [String] {
    let found = TogetherLibrary.readyPair(on: Land.page(mode, choice), in: Land.catalog)
    return Build.ids(found.map { [$0.first, $0.second] } ?? [])
  }

  func testTheReadyMadePairFollowsTheKind() {
    XCTAssertEqual(pair(.land(.booster), LaunchChoice(year: .allYears)), ["b1", "old"], "the next Falcon 9 on the page")
    XCTAssertEqual(pair(.land(.ship)), ["s1", "s2"])
  }

  func testAtRestTheBoosterPageHasNoPairWhenNoSecondLaunchSharesTheRocket() {
    XCTAssertEqual(pair(.land(.booster)), [])
  }

  func testTheReadyMadePairForLaunchesHasNoKind() {
    XCTAssertEqual(pair(.launch), ["b1", "bare"])
  }

  func testStartPlaysTheChosenLaunchesAndTheKindsPairForNone() {
    let ships = Land.page(.land(.ship))
    let started = TogetherLibrary.start(choices: TogetherChoices(), on: ships, in: Land.catalog)
    XCTAssertEqual(Build.ids(started), ["s1", "s2"])
  }

  func testATitleIsTheFirstOfTheKindInTheEntry() {
    let both = Land.launch("x", .starship, landings: ["Ship Catch", "Booster Catch", "Booster Splashdown"])
    XCTAssertEqual(LandingRules.title(in: both, kind: .booster), "Booster Catch")
    XCTAssertEqual(LandingRules.title(in: both, kind: .ship), "Ship Catch")
    XCTAssertNil(LandingRules.title(in: Land.launch("y", .falcon9), kind: .booster))
  }
}
