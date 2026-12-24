@testable import AdAstraCore
import XCTest

@MainActor
final class PreferencesTests: XCTestCase {
  private func makeDefaults() -> UserDefaults {
    let name = "PreferencesTests.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    return UserDefaults(suiteName: name)!
  }

  func testFirstOpeningStartsWithBothFiltersOnAndTheRestOff() {
    let preferences = Preferences(defaults: makeDefaults())
    XCTAssertEqual(preferences.filters, VideoFilters(showsBroadcasts: true, showsVideos: true))
    XCTAssertNil(preferences.multiviewMode)
    XCTAssertFalse(preferences.multiviewControlsShown)
    XCTAssertFalse(preferences.videoDescriptions)
    XCTAssertFalse(preferences.spaceflightTerms)
  }

  func testEveryChoiceIsRememberedByANewInstance() {
    let defaults = makeDefaults()
    let first = Preferences(defaults: defaults)
    first.filters = VideoFilters(showsBroadcasts: false, showsVideos: true)
    first.multiviewMode = .two
    first.multiviewControlsShown = true
    first.videoDescriptions = true
    first.spaceflightTerms = true
    let second = Preferences(defaults: defaults)
    XCTAssertEqual(second.filters, VideoFilters(showsBroadcasts: false, showsVideos: true))
    XCTAssertEqual(second.multiviewMode, .two)
    XCTAssertTrue(second.multiviewControlsShown)
    XCTAssertTrue(second.videoDescriptions)
    XCTAssertTrue(second.spaceflightTerms)
  }

  func testSpaceflightTermsAreKeptApartFromVideoDescriptions() {
    let defaults = makeDefaults()
    let first = Preferences(defaults: defaults)
    first.spaceflightTerms = true
    XCTAssertFalse(Preferences(defaults: defaults).videoDescriptions)
    first.spaceflightTerms = false
    first.videoDescriptions = true
    XCTAssertFalse(Preferences(defaults: defaults).spaceflightTerms)
  }

  func testAStoredSpaceflightTermsOfTheWrongKindReadsAsOff() {
    for wrong in ["yes", "true", 7, [true]] as [Any] {
      let defaults = makeDefaults()
      defaults.set(wrong, forKey: Preferences.spaceflightTermsKey)
      XCTAssertFalse(Preferences(defaults: defaults).spaceflightTerms, "\(wrong)")
    }
  }

  func testEachFilterIsKeptSeparately() {
    let defaults = makeDefaults()
    let first = Preferences(defaults: defaults)
    first.filters = VideoFilters(showsBroadcasts: true, showsVideos: false)
    XCTAssertEqual(Preferences(defaults: defaults).filters, VideoFilters(showsBroadcasts: true, showsVideos: false))
  }

  func testClearingTheModeIsRemembered() {
    let defaults = makeDefaults()
    let first = Preferences(defaults: defaults)
    first.multiviewMode = .upToFour
    first.multiviewMode = nil
    XCTAssertNil(Preferences(defaults: defaults).multiviewMode)
  }

  func testUnknownStoredModeReadsAsNoChoice() {
    let defaults = makeDefaults()
    defaults.set("three", forKey: Preferences.multiviewModeKey)
    XCTAssertNil(Preferences(defaults: defaults).multiviewMode)
  }

  func testStoredValuesOfTheWrongKindFallBackToTheDefaults() {
    let defaults = makeDefaults()
    defaults.set("yes", forKey: Preferences.showsBroadcastsKey)
    defaults.set(7, forKey: Preferences.videoDescriptionsKey)
    let preferences = Preferences(defaults: defaults)
    XCTAssertTrue(preferences.filters.showsBroadcasts)
    XCTAssertFalse(preferences.videoDescriptions)
  }

  func testChangesAreObservable() {
    let preferences = Preferences(defaults: makeDefaults())
    let changed = Locked(false)
    withObservationTracking { _ = preferences.videoDescriptions } onChange: { changed.set(true) }
    preferences.videoDescriptions = true
    XCTAssertTrue(changed.value)
  }
}
