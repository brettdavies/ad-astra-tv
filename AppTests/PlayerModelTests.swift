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
    let waiting = fixture.time.pendingSleepers
    for step in 1 ... 8 {
      await fixture.time.advance(by: 0.125)
      await settle()
      XCTAssertEqual(fixture.player.volume, Float(step - 1) / 8, accuracy: 0.001, "rose before step \(step) was due")
      await fixture.time.advance(by: 0.125)
      let arrived = await waitUntil {
        abs(fixture.player.volume - Float(step) / 8) < 0.001 && (step == 8 || fixture.time.pendingSleepers >= waiting)
      }
      XCTAssertTrue(arrived, "step \(step) of the rise did not arrive, volume \(fixture.player.volume)")
    }
    XCTAssertEqual(fixture.player.volume, 1, accuracy: 0.001)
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
}

@MainActor
extension PlayerModelTests {
  private func assertClosesFirst(_ action: InfoAction, on video: Video, animated: Bool) throws {
    let fixture = try PlayerFixture.make(video: video, test: self)
    let ran = Flag(false)
    ProbeFeature.offer.infoActions = [
      action: {
        XCTAssertEqual(fixture.surface.panelCloses, [animated], "\(action) ran before the panel closed")
        ran.value = true
      },
    ]
    fixture.startAndAttach()
    try trigger(XCTUnwrap(fixture.surface.infoViewActions.first))
    XCTAssertTrue(ran.value, "\(action) did not run its handler")
    XCTAssertEqual(fixture.surface.panelCloses, [animated], "\(action) closed the panel the wrong number of times")
  }

  func testEveryInfoActionClosesThePanelOnceBeforeItsHandlerRuns() throws {
    try assertClosesFirst(.catchUp, on: .live, animated: true)
    try assertClosesFirst(.stopShortVersion, on: .live, animated: true)
    try assertClosesFirst(.fromStart, on: .live, animated: true)
    try assertClosesFirst(.watchLive, on: .live, animated: true)
    try assertClosesFirst(.shortVersion, on: .recorded, animated: true)
    try assertClosesFirst(.fromStart, on: .recorded, animated: true)
  }

  func testWatchLiveOnARecordingClosesThePanelWithoutAnimationBecauseThePlayerIsReplaced() throws {
    try assertClosesFirst(.watchLive, on: .recorded, animated: false)
  }

  func testBackStaysWithAnyItemThatCanAnswerItAndOtherwiseIsUsedUpOrLeaves() {
    for barShown in [true, false] {
      XCTAssertEqual(BackGuardRule.verdict(focus: .controller, barShown: barShown, blocked: false), .pass)
      for focus in [BackGuardRule.Focus.none, .hosted] {
        XCTAssertEqual(BackGuardRule.verdict(focus: focus, barShown: barShown, blocked: true), .pass)
      }
    }
    for focus in [BackGuardRule.Focus.none, .hosted] {
      XCTAssertEqual(BackGuardRule.verdict(focus: focus, barShown: true, blocked: false), .absorb)
      XCTAssertEqual(BackGuardRule.verdict(focus: focus, barShown: false, blocked: false), .leave)
    }
  }

  func testFocusClassFollowsTheControllerThatOwnsTheItem() {
    let root = UIViewController()
    let child = UIViewController()
    root.addChild(child)
    root.view.addSubview(child.view)
    child.didMove(toParent: root)
    let underRoot = UIView()
    root.view.addSubview(underRoot)
    let underChild = UIView()
    child.view.addSubview(underChild)

    XCTAssertEqual(BackGuardRule.focus(of: nil, root: root), .none)
    XCTAssertEqual(BackGuardRule.focus(of: underRoot, root: root), .hosted)
    XCTAssertEqual(BackGuardRule.focus(of: underChild, root: root), .controller)
  }
}
