@testable import AdAstraCore
import XCTest

@MainActor
final class SavedPlacesTests: XCTestCase {
  private func makeDefaults() -> UserDefaults {
    let name = "SavedPlacesTests.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    return UserDefaults(suiteName: name)!
  }

  func testNothingSavedReadsAsNoPlace() {
    XCTAssertNil(SavedPlaces(defaults: makeDefaults()).place(for: "a"))
  }

  func testSavedPlaceIsReadBack() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(100, for: "a")
    XCTAssertEqual(places.place(for: "a"), 100)
  }

  func testPlaceSurvivesANewInstanceOnTheSameDefaults() {
    let defaults = makeDefaults()
    SavedPlaces(defaults: defaults).save(42.5, for: "a")
    XCTAssertEqual(SavedPlaces(defaults: defaults).place(for: "a"), 42.5)
  }

  func testSavingAgainReplacesThePlace() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(10, for: "a")
    places.save(70, for: "a")
    XCTAssertEqual(places.place(for: "a"), 70)
  }

  func testVideosKeepSeparatePlaces() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(10, for: "a")
    places.save(20, for: "b")
    XCTAssertEqual(places.place(for: "a"), 10)
    XCTAssertEqual(places.place(for: "b"), 20)
  }

  func testClearRemovesOnlyThatVideo() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(10, for: "a")
    places.save(20, for: "b")
    places.clear("a")
    XCTAssertNil(places.place(for: "a"))
    XCTAssertEqual(places.place(for: "b"), 20)
  }

  func testClearingAVideoWithNoPlaceChangesNothing() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(20, for: "b")
    places.clear("a")
    XCTAssertEqual(places.place(for: "b"), 20)
  }

  func testNegativeAndNonFiniteSecondsAreNotSaved() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(-1, for: "a")
    places.save(.nan, for: "b")
    places.save(.infinity, for: "c")
    XCTAssertNil(places.place(for: "a"))
    XCTAssertNil(places.place(for: "b"))
    XCTAssertNil(places.place(for: "c"))
  }

  func testRejectedSaveKeepsTheOldPlace() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(30, for: "a")
    places.save(-5, for: "a")
    XCTAssertEqual(places.place(for: "a"), 30)
  }

  func testStoredValueOfTheWrongKindReadsAsNoPlace() {
    let defaults = makeDefaults()
    defaults.set(["a": "later", "b": -3.0, "c": 12.0], forKey: SavedPlaces.storageKey)
    let places = SavedPlaces(defaults: defaults)
    XCTAssertNil(places.place(for: "a"))
    XCTAssertNil(places.place(for: "b"))
    XCTAssertEqual(places.place(for: "c"), 12)
  }

  func testStoredValueThatIsNotADictionaryIsReplacedOnTheNextSave() {
    let defaults = makeDefaults()
    defaults.set("broken", forKey: SavedPlaces.storageKey)
    let places = SavedPlaces(defaults: defaults)
    XCTAssertNil(places.place(for: "a"))
    places.save(8, for: "a")
    XCTAssertEqual(places.place(for: "a"), 8)
  }
}
