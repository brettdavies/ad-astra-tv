import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class PlayerModelPlayPauseTests: XCTestCase {
  private func liveFixture() async throws -> PlayerFixture {
    let fixture = try PlayerFixture.make(video: .live, test: self)
    fixture.startAndAttach()
    _ = await waitUntil { fixture.time.pendingSleepers >= 1 }
    return fixture
  }

  private func press(_ fixture: PlayerFixture) async {
    let armed = fixture.time.pendingSleepers
    fixture.model.playPausePressed()
    _ = await waitUntil { fixture.time.pendingSleepers > armed }
  }

  private func waitOut(_ fixture: PlayerFixture) async {
    await fixture.time.advance(by: PlayerModel.playPauseDelay)
    await settle()
  }

  func testEachPressTogglesOnceAfterTheWaitAndNotBefore() async throws {
    let fixture = try await liveFixture()
    XCTAssertTrue(fixture.player.wantsToPlay)

    await press(fixture)
    await fixture.time.advance(by: PlayerModel.playPauseDelay / 2)
    await settle()
    XCTAssertTrue(fixture.player.wantsToPlay, "toggled before the wait was over")
    await waitOut(fixture)
    XCTAssertFalse(fixture.player.wantsToPlay)

    await press(fixture)
    await waitOut(fixture)
    XCTAssertTrue(fixture.player.wantsToPlay)
    await fixture.tick(2)
    XCTAssertTrue(fixture.player.wantsToPlay, "a later tick toggled again")
  }

  func testNothingHappensWhenTheSystemPausedDuringTheWait() async throws {
    let fixture = try await liveFixture()
    await press(fixture)
    fixture.player.pause()
    await waitOut(fixture)
    XCTAssertFalse(fixture.player.wantsToPlay, "the app played again after the system paused")
  }

  func testNothingHappensWhenTheSystemPlayedDuringTheWait() async throws {
    let fixture = try await liveFixture()
    fixture.player.pause()
    await press(fixture)
    fixture.player.play()
    await waitOut(fixture)
    XCTAssertTrue(fixture.player.wantsToPlay, "the app paused again after the system played")
  }

  func testPlayAfterASystemPauseIsNotPausedAgainWhenAVKitPlays() async throws {
    let fixture = try await liveFixture()
    fixture.player.state = .paused
    await press(fixture)
    fixture.player.play()
    await waitOut(fixture)
    XCTAssertEqual(fixture.player.state, .playing, "the app paused the video AVKit had just played")
  }

  func testPlayAfterASystemPausePlaysWhenAVKitIgnoresThePress() async throws {
    let fixture = try await liveFixture()
    fixture.player.state = .paused
    await press(fixture)
    await waitOut(fixture)
    XCTAssertEqual(fixture.player.state, .playing, "the press did nothing after a system pause")
  }

  func testNothingHappensWhenTheModelClosedDuringTheWait() async throws {
    let fixture = try await liveFixture()
    fixture.player.pause()
    await press(fixture)
    fixture.model.close()
    await waitOut(fixture)
    XCTAssertFalse(fixture.player.wantsToPlay)
  }

  func testNothingHappensWhenThePlayerWasSwappedDuringTheWait() async throws {
    let fixture = try await liveFixture()
    fixture.player.pause()
    await press(fixture)
    let replacement = FakePlayer()
    fixture.model.swapPlayer(to: replacement)
    await waitOut(fixture)
    XCTAssertFalse(fixture.player.wantsToPlay, "the replaced player was toggled")
    XCTAssertFalse(replacement.wantsToPlay, "the new player was toggled")
  }

  func testNothingHappensWhenACoverCameUpDuringTheWait() async throws {
    let fixture = try await liveFixture()
    fixture.player.pause()
    await press(fixture)
    ProbeFeature.offer.cover = AnyView(Text("cover"))
    fixture.model.skip(forward: true)
    XCTAssertNotNil(fixture.model.cover)
    await waitOut(fixture)
    XCTAssertFalse(fixture.player.wantsToPlay)
  }

  func testOnlyLiveVideoWithoutACoverHandlesThePress() async throws {
    let recording = try PlayerFixture.make(video: .recorded, test: self)
    recording.startAndAttach()
    XCTAssertEqual(recording.model.playPauseSituation.buttons.playPause, .system(.toggles))

    let live = try await liveFixture()
    XCTAssertEqual(live.model.playPauseSituation.buttons.playPause, .app(.togglesIfSystemDoesNot))
    ProbeFeature.offer.cover = AnyView(Text("cover"))
    live.model.skip(forward: true)
    XCTAssertEqual(live.model.playPauseSituation.buttons.playPause, .passedOn)
  }
}
