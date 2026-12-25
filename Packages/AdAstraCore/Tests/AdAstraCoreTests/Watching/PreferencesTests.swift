@testable import AdAstraCore
import XCTest

@MainActor
final class PreferencesTests: XCTestCase {
  private func makeDefaults() -> UserDefaults {
    let name = "PreferencesTests.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    return UserDefaults(suiteName: name)!
  }

  func testFirstOpeningStartsWithBroadcastsOnVideosOffAndTheRestOff() {
    let preferences = Preferences(defaults: makeDefaults())
    XCTAssertEqual(preferences.filters, VideoFilters(showsBroadcasts: true, showsVideos: false))
    XCTAssertEqual(preferences.filters, .firstChoice)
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

  func testAStoredChoiceStaysAndASavedBothOffReadsAsBroadcasts() {
    for broadcasts in [true, false] {
      for videos in [true, false] {
        let defaults = makeDefaults()
        defaults.set(broadcasts, forKey: Preferences.showsBroadcastsKey)
        defaults.set(videos, forKey: Preferences.showsVideosKey)
        let expected = broadcasts || videos ? VideoFilters(showsBroadcasts: broadcasts, showsVideos: videos) : .firstChoice
        XCTAssertEqual(Preferences(defaults: defaults).filters, expected, "broadcasts \(broadcasts), videos \(videos)")
      }
    }
  }

  func testEachFilterFallsBackOnItsOwnWhenOnlyTheOtherIsStored() {
    let onlyVideos = makeDefaults()
    onlyVideos.set(true, forKey: Preferences.showsVideosKey)
    XCTAssertEqual(Preferences(defaults: onlyVideos).filters, VideoFilters(showsBroadcasts: true, showsVideos: true))
    let onlyBroadcasts = makeDefaults()
    onlyBroadcasts.set(false, forKey: Preferences.showsBroadcastsKey)
    XCTAssertEqual(Preferences(defaults: onlyBroadcasts).filters, .firstChoice, "both off reads as Broadcasts")
  }

  func testAStoredFilterOfTheWrongKindReadsAsTheFirstChoice() {
    for wrong in ["yes", "true", 7, [true]] as [Any] {
      let defaults = makeDefaults()
      defaults.set(wrong, forKey: Preferences.showsVideosKey)
      defaults.set(wrong, forKey: Preferences.showsBroadcastsKey)
      XCTAssertEqual(Preferences(defaults: defaults).filters, .firstChoice, "\(wrong)")
    }
  }

  func testNoFilterIsStoredUntilTheViewerChangesOne() {
    let defaults = makeDefaults()
    let preferences = Preferences(defaults: defaults)
    XCTAssertNil(defaults.object(forKey: Preferences.showsBroadcastsKey))
    XCTAssertNil(defaults.object(forKey: Preferences.showsVideosKey))
    preferences.filters = VideoFilters(showsBroadcasts: true, showsVideos: true)
    XCTAssertEqual(Preferences(defaults: defaults).filters, VideoFilters(showsBroadcasts: true, showsVideos: true))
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

  func testTheShelfStyleStartsAsCards() {
    XCTAssertEqual(Preferences(defaults: makeDefaults(), shared: makeDefaults()).shelfStyle, .cards)
    XCTAssertEqual(Preferences(defaults: makeDefaults()).shelfStyle, .cards)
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
    preferences.filters = VideoFilters(showsBroadcasts: false, showsVideos: false)
    preferences.multiviewMode = .upToFour
    preferences.multiviewControlsShown = true
    preferences.videoDescriptions = true
    preferences.spaceflightTerms = true
    preferences.shelfStyle = .fullScreen
    let others = [
      Preferences.showsBroadcastsKey, Preferences.showsVideosKey, Preferences.multiviewModeKey,
      Preferences.multiviewControlsShownKey, Preferences.videoDescriptionsKey, Preferences.spaceflightTermsKey,
    ]
    for key in others {
      XCTAssertNil(shared.object(forKey: key), "\(key) went to the shared store")
      XCTAssertNotNil(defaults.object(forKey: key), "\(key) did not stay in the main store")
    }
  }

  func testWithoutASharedStoreTheShelfStyleIsKeptWithTheRest() {
    let defaults = makeDefaults()
    Preferences(defaults: defaults).shelfStyle = .fullScreen
    XCTAssertEqual(defaults.string(forKey: ShelfStyle.key), "fullScreen")
    XCTAssertEqual(Preferences(defaults: defaults).shelfStyle, .fullScreen)
  }

  func testAStoredShelfStyleOfAnUnknownWordReadsAsCards() {
    let shared = makeDefaults()
    shared.set("immersive", forKey: ShelfStyle.key)
    XCTAssertEqual(Preferences(defaults: makeDefaults(), shared: shared).shelfStyle, .cards)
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
    withObservationTracking { _ = preferences.videoDescriptions } onChange: { changed.set(true) }
    preferences.videoDescriptions = true
    XCTAssertTrue(changed.value)
  }
}
