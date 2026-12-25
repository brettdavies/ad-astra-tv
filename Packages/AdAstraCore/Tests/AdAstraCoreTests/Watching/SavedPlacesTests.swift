@testable import AdAstraCore
import XCTest

@MainActor
final class SavedPlacesTests: XCTestCase {
  private func makeDefaults() -> UserDefaults {
    let name = "SavedPlacesTests.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    return UserDefaults(suiteName: name)!
  }

  func testPlaceSurvivesANewInstanceOnTheSameDefaults() {
    let defaults = makeDefaults()
    SavedPlaces(defaults: defaults).save(142.5, for: "a")
    XCTAssertEqual(SavedPlaces(defaults: defaults).place(for: "a"), 142.5)
  }

  func testSavingAgainReplacesThePlace() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(100, for: "a")
    places.save(170, for: "a")
    XCTAssertEqual(places.place(for: "a"), 170)
  }

  func testVideosKeepSeparatePlaces() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(100, for: "a")
    places.save(200, for: "b")
    XCTAssertEqual(places.place(for: "a"), 100)
    XCTAssertEqual(places.place(for: "b"), 200)
  }

  func testClearRemovesOnlyThatVideo() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(100, for: "a")
    places.save(200, for: "b")
    places.clear("a")
    XCTAssertNil(places.place(for: "a"))
    XCTAssertEqual(places.place(for: "b"), 200)
  }

  func testClearingAVideoWithNoPlaceChangesNothing() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(200, for: "b")
    places.clear("a")
    XCTAssertEqual(places.place(for: "b"), 200)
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
    places.save(300, for: "a")
    places.save(-5, for: "a")
    XCTAssertEqual(places.place(for: "a"), 300)
  }

  func testStoredValueOfTheWrongKindReadsAsNoPlace() {
    let defaults = makeDefaults()
    defaults.set(["a": "later", "b": -3.0, "c": 112.0], forKey: SavedPlaces.storageKey)
    let places = SavedPlaces(defaults: defaults)
    XCTAssertNil(places.place(for: "a"))
    XCTAssertNil(places.place(for: "b"))
    XCTAssertEqual(places.place(for: "c"), 112)
  }

  func testStoredValueThatIsNotADictionaryIsReplacedOnTheNextSave() {
    let defaults = makeDefaults()
    defaults.set("broken", forKey: SavedPlaces.storageKey)
    let places = SavedPlaces(defaults: defaults)
    XCTAssertNil(places.place(for: "a"))
    places.save(108, for: "a")
    XCTAssertEqual(places.place(for: "a"), 108)
  }

  func testAPlaceUnderAMinuteReadsAsNoPlaceAndOneFromAMinuteOnReadsAsSaved() {
    let places = SavedPlaces(defaults: makeDefaults())
    places.save(59, for: "short")
    places.save(60, for: "edge")
    places.save(61, for: "long")
    XCTAssertNil(places.place(for: "short"))
    XCTAssertEqual(places.place(for: "edge"), 60)
    XCTAssertEqual(places.place(for: "long"), 61)
  }

  func testAPlaceAlreadyOnTheDeviceUnderAMinuteReadsAsNoPlace() {
    let defaults = makeDefaults()
    defaults.set(["a": 30.0, "b": 59.9, "c": 60.1], forKey: SavedPlaces.storageKey)
    let places = SavedPlaces(defaults: defaults)
    XCTAssertNil(places.place(for: "a"))
    XCTAssertNil(places.place(for: "b"))
    XCTAssertEqual(places.place(for: "c"), 60.1)
  }

  func testAShortPlaceStaysStoredAndComesBackOnceItIsPastAMinute() {
    let defaults = makeDefaults()
    let places = SavedPlaces(defaults: defaults)
    places.save(30, for: "a")
    XCTAssertEqual((defaults.dictionary(forKey: SavedPlaces.storageKey) as? [String: Double])?["a"], 30)
    places.save(90, for: "a")
    XCTAssertEqual(places.place(for: "a"), 90)
  }
}
