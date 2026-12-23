@testable import AdAstraCore
import XCTest

@MainActor
final class PlaceKeeperTests: XCTestCase {
  private func makeKeeper(id: String = "a") -> (PlaceKeeper, SavedPlaces) {
    let name = "PlaceKeeperTests.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    let places = SavedPlaces(defaults: UserDefaults(suiteName: name)!)
    return (PlaceKeeper(places: places, videoID: id), places)
  }

  private func watch(_ keeper: PlaceKeeper, seconds: Int, at position: Double, duration: Double? = 120) {
    for _ in 0 ..< seconds { keeper.tick(elapsed: 1, position: position, duration: duration) }
  }

  func testPlaceNearTheStartIsNotKept() {
    let (keeper, places) = makeKeeper()
    watch(keeper, seconds: 10, at: 4)
    XCTAssertNil(places.place(for: "a"))
  }

  func testPlaceInTheMiddleIsKept() {
    let (keeper, places) = makeKeeper()
    watch(keeper, seconds: 10, at: 100)
    XCTAssertEqual(places.place(for: "a"), 100)
  }

  func testPlaceNearTheEndIsCleared() {
    let (keeper, places) = makeKeeper()
    places.save(100, for: "a")
    watch(keeper, seconds: 10, at: 117)
    XCTAssertNil(places.place(for: "a"))
  }

  func testPlaceNearTheStartClearsAnOlderOne() {
    let (keeper, places) = makeKeeper()
    places.save(100, for: "a")
    watch(keeper, seconds: 10, at: 3)
    XCTAssertNil(places.place(for: "a"))
  }

  func testFiveSecondsFromEitherEndClearsAndJustPastKeeps() {
    let (keeper, places) = makeKeeper()
    watch(keeper, seconds: 10, at: 60)
    keeper.saveNow(position: 5, duration: 120)
    XCTAssertNil(places.place(for: "a"))
    keeper.saveNow(position: 5.5, duration: 120)
    XCTAssertEqual(places.place(for: "a"), 5.5)
    keeper.saveNow(position: 115, duration: 120)
    XCTAssertNil(places.place(for: "a"))
    keeper.saveNow(position: 114.5, duration: 120)
    XCTAssertEqual(places.place(for: "a"), 114.5)
  }

  func testLiveVideoIsNeverSaved() {
    let (keeper, places) = makeKeeper()
    watch(keeper, seconds: 12, at: 600, duration: nil)
    keeper.saveNow(position: 600, duration: nil)
    XCTAssertNil(places.place(for: "a"))
  }

  func testFirstSaveWaitsTenSecondsThenRepeatsEveryTen() {
    let (keeper, places) = makeKeeper()
    for second in 1 ... 9 { keeper.tick(elapsed: 1, position: 30 + Double(second), duration: 600) }
    XCTAssertNil(places.place(for: "a"))
    keeper.tick(elapsed: 1, position: 40, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 40)
    for second in 11 ... 19 { keeper.tick(elapsed: 1, position: 30 + Double(second), duration: 600) }
    XCTAssertEqual(places.place(for: "a"), 40)
    keeper.tick(elapsed: 1, position: 50, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 50)
  }

  func testLeavingSavesWithoutWaitingForTheNextInterval() {
    let (keeper, places) = makeKeeper()
    watch(keeper, seconds: 12, at: 31, duration: 600)
    keeper.saveNow(position: 33, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 33)
  }

  func testLeavingBeforeTheJumpToASavedPlaceKeepsIt() {
    let (keeper, places) = makeKeeper()
    places.save(1200, for: "a")
    keeper.tick(elapsed: 1, position: 0.5, duration: 7200)
    keeper.tick(elapsed: 1, position: 1.5, duration: 7200)
    keeper.saveNow(position: 2, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 1200)
  }

  func testNeverChangesNothing() {
    let (keeper, places) = makeKeeper()
    places.save(50, for: "a")
    keeper.setPolicy(.never)
    watch(keeper, seconds: 20, at: 200, duration: 600)
    keeper.saveNow(position: 300, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 50)
    keeper.saveNow(position: 3, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 50)
  }

  func testAfterKeepsTheOldPlaceUntilThatMuchHasBeenWatched() {
    let (keeper, places) = makeKeeper()
    places.save(50, for: "a")
    keeper.setPolicy(.after(seconds: 300))
    for second in 1 ... 299 { keeper.tick(elapsed: 1, position: 1000 + Double(second), duration: 5000) }
    XCTAssertEqual(places.place(for: "a"), 50)
    keeper.saveNow(position: 1299, duration: 5000)
    XCTAssertEqual(places.place(for: "a"), 50)
    keeper.tick(elapsed: 1, position: 1300, duration: 5000)
    XCTAssertEqual(places.place(for: "a"), 1300)
  }

  func testPolicyChangeRestartsTheCount() {
    let (keeper, places) = makeKeeper()
    places.save(50, for: "a")
    keeper.setPolicy(.after(seconds: 300))
    for second in 1 ... 200 { keeper.tick(elapsed: 1, position: 1000 + Double(second), duration: 5000) }
    keeper.setPolicy(.after(seconds: 300))
    for second in 1 ... 200 { keeper.tick(elapsed: 1, position: 2000 + Double(second), duration: 5000) }
    XCTAssertEqual(places.place(for: "a"), 50)
  }

  func testPolicyIsReadable() {
    let (keeper, _) = makeKeeper()
    XCTAssertEqual(keeper.policy, .save)
    keeper.setPolicy(.after(seconds: 5))
    XCTAssertEqual(keeper.policy, .after(seconds: 5))
  }

  func testAHeldKeeperSavesNothingWhenASaveFallsDue() {
    let (keeper, places) = makeKeeper()
    watch(keeper, seconds: 10, at: 100, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 100)
    keeper.isHeld = true
    watch(keeper, seconds: 25, at: 2806, duration: 7200)
    keeper.saveNow(position: 2806, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 100)
  }

  func testHeldSecondsDoNotCountTowardTheFirstSave() {
    let (keeper, places) = makeKeeper()
    keeper.isHeld = true
    watch(keeper, seconds: 20, at: 300, duration: 7200)
    XCTAssertNil(places.place(for: "a"))
    keeper.isHeld = false
    watch(keeper, seconds: 9, at: 300, duration: 7200)
    XCTAssertNil(places.place(for: "a"))
    watch(keeper, seconds: 1, at: 300, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 300)
  }

  func testAReleasedKeeperSavesTheRealPlaceAndKeepsItsInterval() {
    let (keeper, places) = makeKeeper()
    watch(keeper, seconds: 10, at: 100, duration: 7200)
    keeper.isHeld = true
    watch(keeper, seconds: 30, at: 2806, duration: 7200)
    keeper.isHeld = false
    watch(keeper, seconds: 9, at: 2810, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 100)
    watch(keeper, seconds: 1, at: 2820, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 2820)
    keeper.saveNow(position: 2830, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 2830)
  }

  func testHoldingTwiceAndReleasingOnceReleases() {
    let (keeper, places) = makeKeeper()
    keeper.isHeld = true
    keeper.isHeld = true
    watch(keeper, seconds: 15, at: 400, duration: 7200)
    XCTAssertNil(places.place(for: "a"))
    keeper.isHeld = false
    watch(keeper, seconds: 10, at: 400, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 400)
  }

  func testAPolicyChangeKeepsTheHold() {
    let (keeper, places) = makeKeeper()
    keeper.isHeld = true
    keeper.setPolicy(.save)
    watch(keeper, seconds: 20, at: 400, duration: 7200)
    keeper.saveNow(position: 400, duration: 7200)
    XCTAssertTrue(keeper.isHeld)
    XCTAssertNil(places.place(for: "a"))
  }

  func testAfterCountsOnFromWhereItWasAfterARelease() {
    let (keeper, places) = makeKeeper()
    places.save(50, for: "a")
    keeper.setPolicy(.after(seconds: 300))
    watch(keeper, seconds: 200, at: 1000, duration: 7200)
    keeper.isHeld = true
    watch(keeper, seconds: 500, at: 5000, duration: 7200)
    keeper.isHeld = false
    watch(keeper, seconds: 99, at: 1100, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 50)
    watch(keeper, seconds: 1, at: 1101, duration: 7200)
    XCTAssertEqual(places.place(for: "a"), 1101)
  }
}
