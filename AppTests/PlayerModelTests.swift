import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVKit
import Observation
import SwiftUI
import UIKit
import XCTest

@MainActor
final class PlayerModelTests: XCTestCase {
  private func action(_ title: String) -> UIAction {
    UIAction(title: title, identifier: UIAction.Identifier(title)) { _ in }
  }

  private func offerAllInfoActions() {
    let nothing: @MainActor () -> Void = {}
    ProbeFeature.offer.infoActions = [
      .watchLive: nothing, .catchUp: nothing, .shortVersion: nothing, .stopShortVersion: nothing, .fromStart: nothing,
    ]
  }

  func testTheFirstTwoInfoActionsShowAndTheNextTickDoesNotReassignThem() async throws {
    let fixture = try PlayerFixture.make(test: self)
    offerAllInfoActions()
    fixture.startAndAttach()
    XCTAssertEqual(fixture.surface.infoViewActions.map(\.title), ["Watch Live", "Short Version"])
    let after = fixture.surface.assignments
    XCTAssertEqual(after.info, 1)

    await fixture.tick(3)
    XCTAssertEqual(fixture.surface.assignments, after)
  }

  func testLiveVideoPicksLiveOrder() throws {
    let fixture = try PlayerFixture.make(video: .live, test: self)
    offerAllInfoActions()
    fixture.startAndAttach()
    XCTAssertEqual(fixture.surface.infoViewActions.map(\.title), ["Watch Live", "Catch Up"])
  }

  func testBackWithContextualActionsEmptiesThemAndTheNextBackLeaves() throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.contextualActions = [action("Watch Live")]
    fixture.startAndAttach()
    XCTAssertEqual(fixture.surface.contextualActions.count, 1)

    fixture.model.backPressed()
    XCTAssertTrue(fixture.surface.contextualActions.isEmpty)
    XCTAssertEqual(fixture.feature.count { if case .actionsDismissed = $0 { true } else { false } }, 1)
    XCTAssertFalse(fixture.player.isClosed)
    XCTAssertEqual(fixture.requests.leaves, 0)

    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 1)
    XCTAssertEqual(fixture.model.leaveRequests, 1)
  }

  func testBackWithNothingShowingLeaves() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 1)
    XCTAssertEqual(fixture.feature.count { if case .actionsDismissed = $0 { true } else { false } }, 0)
  }

  func testOwningSkipsEnablesBothDirectionsAndPassesThePressToTheFeature() throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.ownsSkips = true
    fixture.startAndAttach()
    XCTAssertTrue(fixture.surface.ownsSkips)

    fixture.model.skip(forward: true)
    fixture.model.skip(forward: false)
    let directions = fixture.feature.signals.compactMap { signal -> Bool? in
      if case let .skip(forward) = signal { forward } else { nil }
    }
    XCTAssertEqual(directions, [true, false])
    XCTAssertTrue(fixture.player.seekTargets.isEmpty)
  }

  func testInactiveAndActiveChangeNothingAndBackgroundSavesAndPauses() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.player.duration = 600
    fixture.player.position = 100
    await fixture.tick(12)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 100)

    fixture.player.position = 130
    let signals = fixture.feature.signals.count
    fixture.model.scenePhaseChanged(.inactive)
    fixture.model.scenePhaseChanged(.active)
    XCTAssertEqual(fixture.feature.signals.count, signals)
    XCTAssertEqual(fixture.player.state, .playing)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 100)

    fixture.model.scenePhaseChanged(.background)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 130)
    XCTAssertEqual(fixture.player.state, .paused)
    XCTAssertEqual(fixture.feature.count { if case .background = $0 { true } else { false } }, 1)

    fixture.model.scenePhaseChanged(.active)
    XCTAssertEqual(fixture.feature.count { if case .foreground = $0 { true } else { false } }, 1)
  }

  func testSwappingAnOwnedPlayerClosesTheOldOneAndKeepsTheNewOne() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    let replacement = FakePlayer()

    fixture.feature.context.swapPlayer(to: replacement)
    XCTAssertTrue(fixture.player.isClosed)
    XCTAssertFalse(replacement.isClosed)
    XCTAssertTrue(fixture.model.player === replacement)

    replacement.send(.ready)
    let heard = await waitUntil { fixture.feature.count { if case .playback(.ready) = $0 { true } else { false } } == 1 }
    XCTAssertTrue(heard)

    fixture.model.close()
    XCTAssertTrue(replacement.isClosed)
  }

  func testSwappingABorrowedPlayerTellsTheLenderAndClosesNothing() throws {
    let lender = RecordingLender()
    let fixture = try PlayerFixture.make(lender: lender, test: self)
    fixture.startAndAttach()
    XCTAssertTrue(fixture.model.fromMultiview)
    XCTAssertNil(fixture.player.loaded)
    let replacement = FakePlayer()

    fixture.feature.context.swapPlayer(to: replacement)
    XCTAssertEqual(lender.swaps.count, 1)
    XCTAssertTrue(lender.swaps[0].old === fixture.player)
    XCTAssertTrue(lender.swaps[0].new === replacement)
    XCTAssertFalse(fixture.player.isClosed)

    fixture.model.close()
    XCTAssertFalse(fixture.player.isClosed)
    XCTAssertFalse(replacement.isClosed)
  }

  func testAnOwnedPlayerLoadsThePlaybackAddressAndClosesWithTheModel() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    XCTAssertEqual(fixture.player.loaded?.url, Video.recorded.streamURL)
    XCTAssertEqual(fixture.player.loaded?.isLive, false)
    fixture.model.close()
    XCTAssertTrue(fixture.player.isClosed)
    XCTAssertTrue(fixture.feature.isClosed)
  }

  func testEveryFeatureIsRegisteredWhateverTheOptionsSay() throws {
    let fixture = try PlayerFixture.make(options: WatchOptions(showsOffer: false, soundRise: 0, startAt: 90), test: self)
    fixture.startAndAttach()
    XCTAssertEqual(fixture.feature.context.options.showsOffer, false)
    XCTAssertEqual(fixture.feature.context.options.startAt, 90)

    let names = PlayerFeatures.all.map { String(describing: $0) }
    XCTAssertEqual(names.count, 10)
    XCTAssertEqual(Set(names).count, 10)
    let moments = try XCTUnwrap(names.firstIndex(of: "MomentsTab"))
    let videos = try XCTUnwrap(names.firstIndex(of: "VideosTab"))
    XCTAssertLessThan(moments, videos)
  }

  func testTheGuestLineIsAlwaysSetAndTheExplanationFollowsThePreference() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    let facts = PlayerMetadata.facts(for: .recorded)
    XCTAssertEqual(fixture.model.metadata.description, facts)
    XCTAssertTrue(facts.hasPrefix("Video, "))
    XCTAssertFalse(facts.contains("ago"))
    XCTAssertEqual(fixture.model.metadata.date, Video.recorded.date)
    XCTAssertEqual(fixture.model.metadata.title, "A recording")

    fixture.preferences.videoDescriptions = true
    await fixture.tick()
    XCTAssertEqual(fixture.model.metadata.description, facts + "\nAbout the recording.")

    fixture.preferences.videoDescriptions = false
    await fixture.tick()
    XCTAssertEqual(fixture.model.metadata.description, facts)
  }

  func testALiveVideoFactsLineSaysItStarted() {
    XCTAssertTrue(PlayerMetadata.facts(for: .live).hasPrefix("Live broadcast, started "))
  }

  func testTheFeatureSubtitleReachesTheMetadata() throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.subtitle = "Behind live"
    fixture.startAndAttach()
    XCTAssertEqual(fixture.model.metadata.subtitle, "Behind live")
  }

  func testAFiniteVideoSavesItsPlaceAndALiveOneNeverDoes() async throws {
    let recorded = try PlayerFixture.make(test: self)
    recorded.startAndAttach()
    recorded.player.duration = 120
    recorded.player.position = 100
    await recorded.tick(10)
    XCTAssertEqual(recorded.places.place(for: "recorded"), 100)

    let live = try PlayerFixture.make(video: .live, test: self)
    live.startAndAttach()
    live.player.position = 600
    await live.tick(12)
    XCTAssertNil(live.places.place(for: "live"))
  }

  func testAFeatureCanStopThePlaceFromChanging() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.places.save(50, for: "recorded")
    fixture.startAndAttach()
    fixture.feature.context.setPlacePolicy(.never)
    fixture.player.duration = 600
    fixture.player.position = 300
    await fixture.tick(12)
    fixture.model.close()
    XCTAssertEqual(fixture.places.place(for: "recorded"), 50)
  }

  func testLeavingBeforeTheJumpToASavedPlaceKeepsIt() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.places.save(1200, for: "recorded")
    fixture.startAndAttach()
    fixture.player.duration = 7200
    fixture.player.position = 2
    await fixture.tick(2)
    fixture.model.close()
    XCTAssertEqual(fixture.places.place(for: "recorded"), 1200)
  }

  func testTheSoundRisesOverTheRequestedSeconds() async throws {
    let fixture = try PlayerFixture.make(options: WatchOptions(soundRise: 2), test: self)
    fixture.startAndAttach()
    XCTAssertEqual(fixture.player.volume, 0)

    fixture.player.send(.firstFrame)
    _ = await waitUntil { fixture.time.pendingSleepers >= 2 }
    await fixture.time.advance(by: 1)
    await Task.yield()
    XCTAssertEqual(fixture.player.volume, 0.5, accuracy: 0.01)
    await fixture.time.advance(by: 1)
    await Task.yield()
    XCTAssertEqual(fixture.player.volume, 1, accuracy: 0.01)
  }

  func testTheTransportBarSignalFiresOnlyOnChange() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    let count = { fixture.feature.count { if case .transportBar = $0 { true } else { false } } }
    fixture.model.transportBar(visible: false)
    XCTAssertEqual(count(), 0)
    fixture.model.transportBar(visible: true)
    fixture.model.transportBar(visible: true)
    XCTAssertEqual(count(), 1)
    XCTAssertTrue(fixture.model.transportBarVisible)
    fixture.model.transportBar(visible: false)
    fixture.model.transportBar(visible: false)
    XCTAssertEqual(count(), 2)
  }

  func testASwapAfterTheModelClosedClosesTheNewPlayer() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.close()
    let late = FakePlayer()
    fixture.feature.context.swapPlayer(to: late)
    XCTAssertTrue(late.isClosed)
    XCTAssertTrue(fixture.model.player === fixture.player)
  }

  func testAUserMoveToANonNumberIsIgnored() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.userMoved(to: .nan)
    fixture.model.userMoved(to: .infinity)
    fixture.model.userMoved(to: 42)
    let moves = fixture.feature.signals.compactMap { signal -> Double? in
      if case let .userMoved(seconds) = signal { seconds } else { nil }
    }
    XCTAssertEqual(moves, [42])
  }

  func testTheSystemPlayerOwnsBackOnlyWhileItsBarShowsAndNoCoverIsUp() async throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.cover = AnyView(Text("cover"))
    fixture.model.start()
    XCTAssertFalse(fixture.model.playerHandlesBack)
    fixture.model.transportBar(visible: true)
    XCTAssertFalse(fixture.model.playerHandlesBack, "a cover is up")
    XCTAssertFalse(fixture.model.transportBarVisible, "a callback marked the bar as showing under a cover")
    ProbeFeature.offer.cover = nil
    await fixture.tick()
    XCTAssertTrue(fixture.model.playerHandlesBack, "the bar the system reported was forgotten when the cover went")
    fixture.model.transportBar(visible: false)
    XCTAssertFalse(fixture.model.playerHandlesBack)
    fixture.model.transportBar(visible: true)
    XCTAssertTrue(fixture.model.playerHandlesBack)
  }

  func testBackWithACoverGoesStraightToTheCoverEvenWithActionsPending() async throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.contextualActions = [action("Watch Live")]
    fixture.startAndAttach()
    ProbeFeature.offer.cover = AnyView(Text("cover"))
    await fixture.tick()

    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 1, "Back did not reach the cover")
    XCTAssertEqual(fixture.feature.count { if case .actionsDismissed = $0 { true } else { false } }, 0)
    XCTAssertEqual(fixture.surface.contextualActions.count, 1, "Back dismissed the actions hidden behind the cover")
  }

  func testACoverHidesTheBarOnlyWhileItIsUpAndAnUnrepeatedCallbackIsNotLost() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.transportBar(visible: true)
    XCTAssertTrue(fixture.model.playerHandlesBack)

    ProbeFeature.offer.cover = AnyView(Text("cover"))
    await fixture.tick()
    XCTAssertFalse(fixture.model.transportBarVisible, "the cover hides the bar")
    ProbeFeature.offer.cover = nil
    await fixture.tick()
    XCTAssertTrue(fixture.model.playerHandlesBack, "a cover that came and went forgot the bar the system showed")
    let bar = fixture.feature.signals.compactMap { signal -> Bool? in
      if case let .transportBar(visible) = signal { visible } else { nil }
    }
    XCTAssertEqual(bar, [true, false, true])

    fixture.model.transportBar(visible: false)
    ProbeFeature.offer.cover = AnyView(Text("cover"))
    await fixture.tick()
    fixture.model.transportBar(visible: true)
    XCTAssertFalse(fixture.model.transportBarVisible, "a callback during a cover marked the bar as showing")
    ProbeFeature.offer.cover = nil
    await fixture.tick()
    XCTAssertTrue(fixture.model.playerHandlesBack, "a callback during a cover was not kept for when it went away")
  }

  func testWhatAFeatureOffersWhenTheBarIsHiddenForACoverIsNotOverwritten() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.transportBar(visible: true)
    ProbeFeature.onBarHidden = { ProbeFeature.offer.overlay = AnyView(Text("after the bar went")) }

    ProbeFeature.offer.cover = AnyView(Text("cover"))
    await fixture.tick()
    XCTAssertNotNil(fixture.model.cover)
    XCTAssertNotNil(fixture.model.overlay, "the overlay a feature offered in answer to the bar going was overwritten")
  }

  func testTitleAndDescriptionLoseControlAndDirectionCharactersAndAreCapped() {
    let video = Video(
      id: "x", kind: .postedVideo, title: "Line\none\u{202E}evil" + String(repeating: "t", count: 500),
      description: "A\u{200B}B\tC" + String(repeating: "d", count: 5000),
      date: Date(timeIntervalSince1970: 1_800_000_000), streamURL: URL(string: "https://video.twimg.com/x.m3u8")
    )
    let metadata = PlayerMetadata(video: video, subtitle: nil, showsExplanation: true)
    XCTAssertTrue(metadata.title.hasPrefix("Line oneevil"))
    XCTAssertEqual(metadata.title.count, PlayerMetadata.titleLimit)
    let explanation = metadata.description.split(separator: "\n", maxSplits: 1).last.map(String.init) ?? ""
    XCTAssertTrue(explanation.hasPrefix("AB C"))
    XCTAssertEqual(explanation.count, PlayerMetadata.explanationLimit)
  }

  private func video(withPicture picture: URL?) -> Video {
    var video = Video.recorded
    video.images = VideoImages(wide: picture)
    return video
  }

  private func artworkItems(_ metadata: PlayerMetadata) -> [AVMetadataItem] {
    metadata.externalMetadata.filter { $0.identifier == .commonIdentifierArtwork }
  }

  func testThePictureBecomesTheArtworkOnceItHasLoaded() async throws {
    let picture = Data([1, 2, 3])
    let asked = AddressLog()
    let wide = try XCTUnwrap(URL(string: "https://catalog.example/wide.png"))
    let fixture = try PlayerFixture.make(
      video: video(withPicture: wide),
      loadArtwork: { url in
        asked.record(url)
        return picture
      }, test: self
    )
    XCTAssertTrue(artworkItems(fixture.model.metadata).isEmpty)

    fixture.model.start()
    let loaded = await waitUntil { fixture.model.metadata.artwork == picture }
    XCTAssertTrue(loaded, "the picture never reached the metadata")
    let item = try XCTUnwrap(artworkItems(fixture.model.metadata).first)
    let value = try await item.load(.value) as? Data
    XCTAssertEqual(value, picture)
    XCTAssertEqual(asked.addresses, [wide])
  }

  func testAMissingPictureMeansNoArtwork() async throws {
    let fixture = try PlayerFixture.make(
      video: video(withPicture: URL(string: "https://catalog.example/gone.png")), loadArtwork: { _ in nil }, test: self
    )
    fixture.startAndAttach()
    await fixture.tick(3)
    XCTAssertNil(fixture.model.metadata.artwork)
    XCTAssertTrue(artworkItems(fixture.model.metadata).isEmpty)
  }

  func testAVideoWithoutAPictureAsksForNone() async throws {
    let asked = AddressLog()
    let fixture = try PlayerFixture.make(
      video: video(withPicture: nil),
      loadArtwork: { url in
        asked.record(url)
        return Data([9])
      }, test: self
    )
    fixture.startAndAttach()
    await fixture.tick(3)
    XCTAssertTrue(asked.addresses.isEmpty)
    XCTAssertNil(fixture.model.metadata.artwork)
  }

  func testTicksLeaveActionsTabsAndMenuItemsAlone() async throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.contextualActions = [action("Watch Live")]
    ProbeFeature.offer.infoTabs = [UIViewController()]
    ProbeFeature.offer.menuItems = [action("Menu")]
    ProbeFeature.offer.ownsSkips = true
    fixture.startAndAttach()
    let after = fixture.surface.assignments
    XCTAssertEqual(after, FakeSurface.Assignments(contextual: 1, info: 0, tabs: 1, menu: 1, skips: 1))

    await fixture.tick(3)
    XCTAssertEqual(fixture.surface.assignments, after)
  }

  func testEverySignalReachesEveryFeatureAndTheirChromeIsMergedInOrder() async throws {
    let fixture = try PlayerFixture.make(featureTypes: [ProbeFeature.self, SecondProbe.self], test: self)
    ProbeFeature.offer.contextualActions = [action("first")]
    SecondProbe.offer.contextualActions = [action("second")]
    fixture.startAndAttach()
    XCTAssertEqual(fixture.surface.contextualActions.map(\.title), ["first", "second"])

    fixture.model.transportBar(visible: true)
    fixture.model.skip(forward: true)
    await fixture.tick()
    let second = try XCTUnwrap(SecondProbe.instances.first)
    XCTAssertEqual(fixture.feature.signals.count, second.signals.count)
    XCTAssertGreaterThanOrEqual(second.signals.count, 3)
  }

  func testAnOverlayThatChangesOnATickReplacesTheShownOne() async throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.overlay = AnyView(Text("first"))
    fixture.startAndAttach()
    XCTAssertNotNil(fixture.model.overlay)

    let replaced = Flag(false)
    withObservationTracking {
      _ = fixture.model.overlay
    } onChange: {
      MainActor.assumeIsolated { replaced.value = true }
    }
    ProbeFeature.offer.overlay = AnyView(Color.red)
    await fixture.tick()
    XCTAssertTrue(replaced.value, "a changed overlay was not shown")

    ProbeFeature.offer.overlay = nil
    await fixture.tick()
    XCTAssertNil(fixture.model.overlay)
  }

  func testTheSystemPlayerTakesSkipBehaviorFromTheModel() {
    let controller = AVPlayerViewController()
    controller.ownsSkips = true
    XCTAssertEqual(controller.skippingBehavior, .skipItem)
    XCTAssertTrue(controller.isSkipForwardEnabled)
    XCTAssertTrue(controller.isSkipBackwardEnabled)
    controller.ownsSkips = false
    XCTAssertEqual(controller.skippingBehavior, .default)
  }

  func testGoingToTheBackgroundDuringAnInterruptionIsNotUndoneWhenItEnds() async throws {
    let center = NotificationCenter()
    let fixture = try PlayerFixture.make(session: PlaybackSession(center: center), test: self)
    fixture.model.start()
    XCTAssertEqual(fixture.player.state, .playing)

    interrupt(center, .began)
    try await Task.sleep(for: .milliseconds(100))
    fixture.model.scenePhaseChanged(.background)
    interrupt(center, .ended, resume: true)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(fixture.player.state, .paused, "going to the background was undone when the interruption ended")
  }

  func testAnInterruptionThatEndsWithoutTheSystemsSayClearsTheRequestToPlay() async throws {
    let center = NotificationCenter()
    let fixture = try PlayerFixture.make(session: PlaybackSession(center: center), test: self)
    fixture.model.start()
    XCTAssertTrue(fixture.player.wantsToPlay)

    interrupt(center, .began)
    fixture.player.state = .paused
    try await Task.sleep(for: .milliseconds(100))
    interrupt(center, .ended)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(fixture.player.state, .paused)
    XCTAssertFalse(fixture.player.wantsToPlay, "the player still wanted to play after the system declined")
  }

  func testAnInterruptionThatEndsWithoutTheSystemsSayLeavesAVideoTheViewerRestarted() async throws {
    let center = NotificationCenter()
    let fixture = try PlayerFixture.make(session: PlaybackSession(center: center), test: self)
    fixture.model.start()

    interrupt(center, .began)
    fixture.player.state = .paused
    try await Task.sleep(for: .milliseconds(100))
    fixture.player.play()
    interrupt(center, .ended)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(fixture.player.state, .playing, "a video the viewer restarted during the interruption was paused")
  }

  private func interrupt(_ center: NotificationCenter, _ type: AVAudioSession.InterruptionType, resume: Bool = false) {
    center.post(
      name: AVAudioSession.interruptionNotification, object: nil,
      userInfo: [
        AVAudioSessionInterruptionTypeKey: type.rawValue,
        AVAudioSessionInterruptionOptionKey: resume ? AVAudioSession.InterruptionOptions.shouldResume.rawValue : 0,
      ]
    )
  }

  func testAnInterruptionResumesAPlayingVideoAndLeavesAPausedOneAlone() async throws {
    let center = NotificationCenter()
    let fixture = try PlayerFixture.make(session: PlaybackSession(center: center), test: self)
    fixture.model.start()
    XCTAssertEqual(fixture.player.state, .playing)

    fixture.player.state = .paused
    interrupt(center, .began)
    try await Task.sleep(for: .milliseconds(100))
    interrupt(center, .ended, resume: true)
    let resumed = await waitUntil { fixture.player.state == .playing }
    XCTAssertTrue(resumed, "a playing video was not resumed")

    fixture.player.pause()
    interrupt(center, .began)
    try await Task.sleep(for: .milliseconds(100))
    interrupt(center, .ended, resume: true)
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertEqual(fixture.player.state, .paused, "a video the viewer paused started playing")
  }
}
