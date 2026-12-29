@testable import AdAstraCore
import XCTest

@MainActor
final class PreferencesTests: XCTestCase {
  private func makeDefaults() -> UserDefaults {
    let name = "PreferencesTests.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    return UserDefaults(suiteName: name)!
  }

  func testFirstOpeningStartsWithTheSwitchesOff() {
    let preferences = Preferences(defaults: makeDefaults())
    XCTAssertFalse(preferences.spaceflightTerms)
  }

  func testEveryChoiceIsRememberedByANewInstance() {
    let defaults = makeDefaults()
    let first = Preferences(defaults: defaults)
    first.spaceflightTerms = true
    first.partsHints = 2
    first.momentsLabels = 1
    let second = Preferences(defaults: defaults)
    XCTAssertTrue(second.spaceflightTerms)
    XCTAssertEqual(second.partsHints, 2)
    XCTAssertEqual(second.momentsLabels, 1)
  }

  func testAStoredSpaceflightTermsOfTheWrongKindReadsAsOff() {
    for wrong in ["yes", "true", 7, [true]] as [Any] {
      let defaults = makeDefaults()
      defaults.set(wrong, forKey: Preferences.spaceflightTermsKey)
      XCTAssertFalse(Preferences(defaults: defaults).spaceflightTerms, "\(wrong)")
    }
  }

  func testTheShelfStyleIsKeptInTheSharedStoreAndNowhereElse() {
    let defaults = makeDefaults()
    let shared = makeDefaults()
    let first = Preferences(defaults: defaults, shared: shared)
    first.shelfStyle = .fullScreen
    XCTAssertEqual(shared.string(forKey: ShelfStyle.key), "fullScreen")
    XCTAssertNil(defaults.object(forKey: ShelfStyle.key), "the style went to the other store")
    XCTAssertEqual(Preferences(defaults: defaults, shared: shared).shelfStyle, .fullScreen)
    XCTAssertEqual(Preferences(defaults: defaults).shelfStyle, .cards, "a store of its own is not the shared one")
    first.shelfStyle = .cards
    XCTAssertEqual(Preferences(defaults: defaults, shared: shared).shelfStyle, .cards)
  }

  func testTheOtherSettingsStayOutOfTheSharedStore() {
    let defaults = makeDefaults()
    let shared = makeDefaults()
    let preferences = Preferences(defaults: defaults, shared: shared)
    preferences.spaceflightTerms = true
    preferences.shelfStyle = .fullScreen
    let key = Preferences.spaceflightTermsKey
    XCTAssertNil(shared.object(forKey: key), "\(key) went to the shared store")
    XCTAssertNotNil(defaults.object(forKey: key), "\(key) did not stay in the main store")
  }

  func testWithoutASharedStoreTheShelfStyleIsKeptWithTheRest() {
    let defaults = makeDefaults()
    Preferences(defaults: defaults).shelfStyle = .fullScreen
    XCTAssertEqual(defaults.string(forKey: ShelfStyle.key), "fullScreen")
    XCTAssertEqual(Preferences(defaults: defaults).shelfStyle, .fullScreen)
  }

  func testAChangeOfTheShelfStyleIsObservable() {
    let preferences = Preferences(defaults: makeDefaults(), shared: makeDefaults())
    let changed = Locked(false)
    withObservationTracking { _ = preferences.shelfStyle } onChange: { changed.set(true) }
    preferences.shelfStyle = .fullScreen
    XCTAssertTrue(changed.value)
  }

  func testChangesAreObservable() {
    let preferences = Preferences(defaults: makeDefaults())
    let changed = Locked(false)
    withObservationTracking { _ = preferences.spaceflightTerms } onChange: { changed.set(true) }
    preferences.spaceflightTerms = true
    XCTAssertTrue(changed.value)
  }
}
