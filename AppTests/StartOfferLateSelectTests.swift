import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class StartOfferLateSelectTests: XCTestCase {
  private struct Scene {
    let name: String
    let model: PlayerModel
    let player: FakePlayer
    let time: ManualTime
    let surface: FakeSurface
    let contextual: () -> [String]
    let open: () async -> Void
    let ticks: (Int) async -> Void
    let lifetime: Int
  }

  private func openingOffer() async throws -> Scene {
    let rig = try await StartOfferRig.make(video: .flown(live: true), events: [], features: [LiveOffer.self], test: self)
    return Scene(
      name: "opening offer", model: rig.model, player: rig.player, time: rig.time, surface: rig.fixture.surface,
      contextual: { rig.contextual },
      open: { await rig.tick() }, ticks: { await rig.tick($0) }, lifetime: 7
    )
  }

  private func startOffer() async throws -> Scene {
    let rig = try await StartOfferRig.make(test: self)
    return Scene(
      name: "start offer", model: rig.model, player: rig.player, time: rig.time, surface: rig.fixture.surface,
      contextual: { rig.contextual },
      open: { await rig.tick() }, ticks: { await rig.tick($0) }, lifetime: 7
    )
  }

  private func goLiveOffer() async throws -> Scene {
    let fixture = try PlaybackFixture.make(featureTypes: [GoLiveOffer.self], test: self)
    func entries(other: String) -> [PlaybackManifest.Entry] {
      [
        PlaybackManifest.Entry(id: "recorded", state: "ended", stream: PlaybackManifest.address("recorded")),
        PlaybackManifest.Entry(id: "other", state: other, stream: PlaybackManifest.address("other"), age: 100),
      ]
    }
    await fixture.publish(entries(other: "ended"), started: false)
    fixture.startAndAttach()
    return Scene(
      name: "go-live offer", model: fixture.model, player: fixture.player, time: fixture.time, surface: fixture.surface,
      contextual: { fixture.contextual }, open: { await fixture.publish(entries(other: "live"), started: true) },
      ticks: { await fixture.tick($0) }, lifetime: 14
    )
  }

  private func eachOffer(_ body: (Scene) async throws -> Void) async throws {
    for make in [openingOffer, startOffer, goLiveOffer] {
      let scene = try await make()
      await scene.open()
      XCTAssertEqual(scene.contextual().count, 2, "\(scene.name) did not show")
      try await body(scene)
    }
  }

  private func expire(_ scene: Scene) async {
    await scene.ticks(scene.lifetime)
    XCTAssertEqual(scene.contextual().count, 2, "\(scene.name) left early")
    await scene.ticks(1)
    XCTAssertEqual(scene.contextual(), [], "\(scene.name) did not leave by itself")
  }

  private func selectThenPause(_ scene: Scene) async {
    scene.model.selectPressed()
    scene.player.pause()
    scene.player.send(.state(.paused))
    await settle()
  }

  func testASelectLessThanASecondAfterTheOfferLeavesByItselfLeavesTheVideoPlaying() async throws {
    try await eachOffer { scene in
      await expire(scene)
      await scene.time.advanceAndWait(by: 0.875)
      await selectThenPause(scene)
      XCTAssertEqual(scene.player.state, .playing, scene.name)
    }
  }

  func testASelectMoreThanASecondAfterItLeavesPausesAsUsualEvenWithTicksRunning() async throws {
    try await eachOffer { scene in
      await expire(scene)
      await scene.time.advanceAndWait(by: 1.125)
      await selectThenPause(scene)
      XCTAssertEqual(scene.player.state, .paused, scene.name)
    }
  }

  func testAPauseThatComesMoreThanASecondAfterTheSelectIsLeftAlone() async throws {
    try await eachOffer { scene in
      await expire(scene)
      await scene.time.advanceAndWait(by: 0.5)
      scene.model.selectPressed()
      await scene.time.advanceAndWait(by: 1.25)
      scene.player.pause()
      scene.player.send(.state(.paused))
      await settle()
      XCTAssertEqual(scene.player.state, .paused, scene.name)
    }
  }

  func testPlayPauseInThatSecondPausesBecauseOnlySelectIsMeantToKeepWatching() async throws {
    try await eachOffer { scene in
      await expire(scene)
      await scene.time.advanceAndWait(by: 0.5)
      scene.player.pause()
      scene.player.send(.state(.paused))
      await settle()
      XCTAssertEqual(scene.player.state, .paused, scene.name)
    }
  }

  func testAfterKeepWatchingASelectPausesAsUsual() async throws {
    try await eachOffer { scene in
      let button = try XCTUnwrap(scene.surface.contextualActions.last)
      XCTAssertEqual(button.title, "Keep Watching")
      button.performWithSender(nil, target: nil)
      await scene.time.advanceAndWait(by: 0.5)
      await selectThenPause(scene)
      XCTAssertEqual(scene.player.state, .paused, scene.name)
    }
  }

  func testAfterBackASelectPausesAsUsual() async throws {
    try await eachOffer { scene in
      scene.model.backPressed()
      await scene.time.advanceAndWait(by: 0.5)
      await selectThenPause(scene)
      XCTAssertEqual(scene.player.state, .paused, scene.name)
    }
  }

  func testOnlyTheFirstSelectInTheSecondIsKeptFromPausing() async throws {
    try await eachOffer { scene in
      await expire(scene)
      await scene.time.advanceAndWait(by: 0.25)
      await selectThenPause(scene)
      XCTAssertEqual(scene.player.state, .playing, scene.name)
      await scene.time.advanceAndWait(by: 0.125)
      await selectThenPause(scene)
      XCTAssertEqual(scene.player.state, .paused, scene.name)
    }
  }

  func testAnOfferWithdrawnBecauseItsBroadcastEndedCountsAsLeavingByItself() async throws {
    let fixture = try PlaybackFixture.make(featureTypes: [GoLiveOffer.self], test: self)
    let own = PlaybackManifest.Entry(id: "recorded", state: "ended", stream: PlaybackManifest.address("recorded"))
    func other(_ state: String) -> PlaybackManifest.Entry {
      PlaybackManifest.Entry(id: "other", state: state, stream: PlaybackManifest.address("other"), age: 100)
    }
    await fixture.publish([own, other("ended")], started: false)
    fixture.startAndAttach()
    await fixture.publish([own, other("live")], started: true)
    XCTAssertEqual(fixture.contextual.count, 2)
    await fixture.publish([own, other("ended")], started: true)
    XCTAssertEqual(fixture.contextual, [])
    fixture.model.selectPressed()
    fixture.player.pause()
    fixture.player.send(.state(.paused))
    await settle()
    XCTAssertEqual(fixture.player.state, .playing)
  }

  func testAnOfferHiddenByTheControlsWhenItsBroadcastEndsIsNotLeavingByItself() async throws {
    let fixture = try PlaybackFixture.make(featureTypes: [GoLiveOffer.self], test: self)
    let own = PlaybackManifest.Entry(id: "recorded", state: "ended", stream: PlaybackManifest.address("recorded"))
    func other(_ state: String) -> PlaybackManifest.Entry {
      PlaybackManifest.Entry(id: "other", state: state, stream: PlaybackManifest.address("other"), age: 100)
    }
    await fixture.publish([own, other("ended")], started: false)
    fixture.startAndAttach()
    await fixture.publish([own, other("live")], started: true)
    fixture.model.transportBar(visible: true)
    XCTAssertEqual(fixture.contextual, [])
    await fixture.publish([own, other("ended")], started: true)
    fixture.model.selectPressed()
    fixture.player.pause()
    fixture.player.send(.state(.paused))
    await settle()
    XCTAssertEqual(fixture.player.state, .paused)
  }

  func testOnlySelectIsWatchedByTheObserverOnThePlayer() {
    let select = NSNumber(value: UIPress.PressType.select.rawValue)
    let only = PressObserver.PressRecognizer(pressTypes: [.select])
    XCTAssertEqual(only.allowedPressTypes, [select])
    let playPause = NSNumber(value: UIPress.PressType.playPause.rawValue)
    XCTAssertTrue(PressObserver.PressRecognizer(pressTypes: PressObserver.allWatched).allowedPressTypes.contains(playPause))
  }
}
