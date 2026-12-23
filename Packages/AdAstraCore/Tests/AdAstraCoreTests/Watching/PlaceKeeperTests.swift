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

  func testPlaceNearTheStartIsNotKept() {
    let (keeper, places) = makeKeeper()
    keeper.tick(elapsed: 1, position: 4, duration: 120)
    XCTAssertNil(places.place(for: "a"))
  }

  func testPlaceInTheMiddleIsKept() {
    let (keeper, places) = makeKeeper()
    keeper.tick(elapsed: 1, position: 100, duration: 120)
    XCTAssertEqual(places.place(for: "a"), 100)
  }

  func testPlaceNearTheEndIsCleared() {
    let (keeper, places) = makeKeeper()
    places.save(100, for: "a")
    keeper.tick(elapsed: 1, position: 117, duration: 120)
    XCTAssertNil(places.place(for: "a"))
  }

  func testPlaceNearTheStartClearsAnOlderOne() {
    let (keeper, places) = makeKeeper()
    places.save(100, for: "a")
    keeper.saveNow(position: 3, duration: 120)
    XCTAssertNil(places.place(for: "a"))
  }

  func testFiveSecondsFromEitherEndClearsAndJustPastKeeps() {
    let (keeper, places) = makeKeeper()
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
    keeper.tick(elapsed: 1, position: 600, duration: nil)
    keeper.saveNow(position: 600, duration: nil)
    XCTAssertNil(places.place(for: "a"))
  }

  func testSavesEveryTenSecondsOfWatching() {
    let (keeper, places) = makeKeeper()
    keeper.tick(elapsed: 1, position: 31, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 31)
    for second in 2...10 { keeper.tick(elapsed: 1, position: 30 + Double(second), duration: 600) }
    XCTAssertEqual(places.place(for: "a"), 31)
    keeper.tick(elapsed: 1, position: 41, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 41)
  }

  func testLeavingSavesWithoutWaitingForTheInterval() {
    let (keeper, places) = makeKeeper()
    keeper.tick(elapsed: 1, position: 31, duration: 600)
    keeper.saveNow(position: 33, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 33)
  }

  func testNeverChangesNothing() {
    let (keeper, places) = makeKeeper()
    places.save(50, for: "a")
    keeper.setPolicy(.never)
    keeper.tick(elapsed: 1, position: 200, duration: 600)
    keeper.saveNow(position: 300, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 50)
    keeper.saveNow(position: 3, duration: 600)
    XCTAssertEqual(places.place(for: "a"), 50)
  }

  func testAfterKeepsTheOldPlaceUntilThatMuchHasBeenWatched() {
    let (keeper, places) = makeKeeper()
    places.save(50, for: "a")
    keeper.setPolicy(.after(seconds: 300))
    for second in 1...299 { keeper.tick(elapsed: 1, position: 1000 + Double(second), duration: 5000) }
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
    for second in 1...200 { keeper.tick(elapsed: 1, position: 1000 + Double(second), duration: 5000) }
    keeper.setPolicy(.after(seconds: 300))
    for second in 1...200 { keeper.tick(elapsed: 1, position: 2000 + Double(second), duration: 5000) }
    XCTAssertEqual(places.place(for: "a"), 50)
  }

  func testPolicyIsReadable() {
    let (keeper, _) = makeKeeper()
    XCTAssertEqual(keeper.policy, .save)
    keeper.setPolicy(.after(seconds: 5))
    XCTAssertEqual(keeper.policy, .after(seconds: 5))
  }
}
