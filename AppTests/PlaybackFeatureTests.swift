import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PlaybackFeatureTests: XCTestCase {
  private func openingFixture(options: WatchOptions = WatchOptions()) throws -> PlaybackFixture {
    try PlaybackFixture.make(video: .live, options: options, featureTypes: [LiveOffer.self], test: self)
  }

  func testTheTimerCountsOnlyShownSecondsAndNeverEndsWhileAssistiveTechnologyIsOn() {
    var timer = LiveOfferTimer(lifetime: 8)
    for _ in 0 ..< 7 { timer.tick(isShowing: true, holdsTimers: false) }
    timer.tick(isShowing: false, holdsTimers: false)
    XCTAssertFalse(timer.isOver)
    timer.tick(isShowing: true, holdsTimers: false)
    XCTAssertTrue(timer.isOver)

    var held = LiveOfferTimer(lifetime: 15)
    for _ in 0 ..< 60 { held.tick(isShowing: true, holdsTimers: true) }
    XCTAssertFalse(held.isOver)
    XCTAssertEqual(held.shownSeconds, 0)
  }

  func testAnOfferThatReplacesAShowingOneIsAnnouncedToo() {
    var heard: [String] = []
    LiveOfferPresenter.announce = { heard.append($0) }
    addTeardownBlock { @MainActor in LiveOfferPresenter.announce = { Announcer.post($0) } }
    let presenter = LiveOfferPresenter(lifetime: 15, actions: [])
    presenter.open(title: "A is live", showsLiveBadge: false, announcement: "A is live.")
    presenter.update(isPlaying: true)
    presenter.update(isPlaying: true)
    XCTAssertEqual(heard, ["A is live."])
    presenter.open(title: "B is live", showsLiveBadge: false, announcement: "B is live.")
    presenter.update(isPlaying: true)
    XCTAssertEqual(heard, ["A is live.", "B is live."])
  }

  func testTheOpeningOfferHasKeepWatchingLastAndLeavesAfterEightShownSeconds() async throws {
    let fixture = try openingFixture()
    fixture.startAndAttach()
    XCTAssertEqual(fixture.contextual, [])
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, ["Watch from Start", "Keep Watching"])
    XCTAssertTrue(fixture.overlayShown)
    await fixture.tick(7)
    XCTAssertEqual(fixture.contextual.count, 2)
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertFalse(fixture.overlayShown)
  }

  func testTheOpeningOfferIsLeftOutWhenTheScreenAsksForNoOffer() async throws {
    let fixture = try openingFixture(options: WatchOptions(showsOffer: false))
    fixture.startAndAttach()
    await fixture.tick(3)
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertFalse(fixture.overlayShown)
  }

  func testNoOfferOpensForARecording() async throws {
    let fixture = try PlaybackFixture.make(featureTypes: [LiveOffer.self], test: self)
    fixture.startAndAttach()
    await fixture.tick(3)
    XCTAssertEqual(fixture.contextual, [])
  }

  func testTheControlsHoldTheOfferBackAndTheyDoNotUseUpItsTime() async throws {
    let fixture = try openingFixture()
    fixture.startAndAttach()
    await fixture.tick()
    fixture.model.transportBar(visible: true)
    XCTAssertEqual(fixture.contextual, [])
    await fixture.tick(20)
    fixture.model.transportBar(visible: false)
    XCTAssertEqual(fixture.contextual.count, 2)
    await fixture.tick(7)
    XCTAssertEqual(fixture.contextual.count, 2)
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, [])
  }

  func testAPausedVideoShowsNoOffer() async throws {
    let fixture = try openingFixture()
    fixture.startAndAttach()
    fixture.player.pause()
    await fixture.tick(5)
    XCTAssertEqual(fixture.contextual, [])
    fixture.player.play()
    await fixture.tick()
    XCTAssertEqual(fixture.contextual.count, 2)
  }

  func testBackRemovesTheButtonsAndTheTitleAndTheVideoPlaysOn() async throws {
    let fixture = try openingFixture()
    fixture.startAndAttach()
    await fixture.tick()
    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 0)
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertEqual(fixture.player.state, .playing)
    await fixture.tick(20)
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertFalse(fixture.overlayShown)
  }

  func testADismissalMeantForAnotherFeatureLeavesAHeldOfferAlone() async throws {
    ProbeFeature.reset()
    addTeardownBlock { ProbeFeature.reset() }
    let fixture = try PlaybackFixture.make(
      video: .live, featureTypes: [LiveOffer.self, ProbeFeature.self], test: self
    )
    fixture.startAndAttach()
    fixture.player.pause()
    ProbeFeature.offer.contextualActions = [action("Other")]
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, ["Other"])
    fixture.model.backPressed()
    fixture.player.play()
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, ["Watch from Start", "Keep Watching"])
  }

  func testKeepWatchingChangesNothingButTheOffer() async throws {
    let fixture = try openingFixture()
    fixture.startAndAttach()
    await fixture.tick()
    try trigger(XCTUnwrap(fixture.surface.contextualActions.last))
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertTrue(fixture.player.seekTargets.isEmpty)
    XCTAssertTrue(fixture.requests.requests.isEmpty)
    XCTAssertEqual(fixture.player.state, .playing)
  }

  func testWatchFromStartSeeksToTheStartOfTheSeekableRange() async throws {
    let fixture = try openingFixture()
    fixture.player.seekableRange = 100 ... 700
    fixture.startAndAttach()
    await fixture.tick()
    try trigger(XCTUnwrap(fixture.surface.contextualActions.first))
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [100])
  }

  func testBehindTheEndThePanelSaysSoUnderTheTitleAndWatchLiveAppearsInTwoPlaces() async throws {
    let fixture = try openingFixture(options: WatchOptions(showsOffer: false))
    fixture.player.seekableRange = 0 ... 720
    fixture.player.position = 0
    fixture.startAndAttach()
    await fixture.tick()
    XCTAssertEqual(fixture.panelLines.first, "12 min behind")
    XCTAssertNil(fixture.subtitle, "the panel shows a subtitle in place of the title")
    XCTAssertEqual(fixture.infoTitles, ["Watch Live", "Watch from Start"])
    XCTAssertEqual(fixture.surface.transportBarCustomMenuItems.count, 1)

    try trigger(XCTUnwrap(fixture.surface.infoViewActions.first))
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [720])

    fixture.player.position = 715
    await fixture.tick()
    XCTAssertFalse(fixture.panelLines.contains { $0.hasSuffix("behind") })
    XCTAssertEqual(fixture.infoTitles, ["Watch from Start"])
    XCTAssertTrue(fixture.surface.transportBarCustomMenuItems.isEmpty)
  }

  func testWatchFromStartIsOfferedInThePanelAtTheLiveEdgeAndSeeksToTheStartOfTheRange() async throws {
    let fixture = try openingFixture(options: WatchOptions(showsOffer: false))
    fixture.player.seekableRange = 100 ... 700
    fixture.startAndAttach()
    fixture.player.position = 700
    await fixture.tick()
    XCTAssertNil(fixture.subtitle)
    XCTAssertEqual(fixture.infoTitles, ["Watch from Start"])

    try trigger(XCTUnwrap(fixture.surface.infoViewActions.first))
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [100])
    XCTAssertEqual(fixture.surface.panelCloses, [true])
  }

  func testWatchFromStartIsOfferedBehindTheEdgeToo() async throws {
    let fixture = try openingFixture(options: WatchOptions(showsOffer: false))
    fixture.player.seekableRange = 100 ... 700
    fixture.startAndAttach()
    fixture.player.position = 300
    await fixture.tick()
    XCTAssertEqual(fixture.infoTitles, ["Watch Live", "Watch from Start"])

    try trigger(XCTUnwrap(fixture.surface.infoViewActions.last))
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [100])
  }

  func testNoWatchFromStartIsOfferedInThePanelForARecordingWithoutASavedPlace() async throws {
    let fixture = try PlaybackFixture.make(featureTypes: [LiveOffer.self], test: self)
    fixture.startAndAttach()
    await fixture.tick(2)
    XCTAssertEqual(fixture.infoTitles, [])
  }
}
