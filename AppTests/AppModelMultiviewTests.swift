import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class AppModelMultiviewTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func inTheSplit(_ count: Int = 3) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data((1 ... count).map { Feed.live("v\($0)", minutesAgo: Double($0) * 10) }))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "multiview" }
    XCTAssertTrue(ok, "the split did not open")
    return fixture
  }

  private func fake(_ fixture: AppFixture, _ id: String) throws -> FakePlayer {
    try XCTUnwrap(fixture.model.multiview?.tile(id)?.player as? FakePlayer)
  }

  func testAPressOpensThatTilesOwnPlayerFullScreenAndBackReturnsToTheSplit() async throws {
    let fixture = try await inTheSplit()
    fixture.model.openTile("v2")
    guard case let .player(player) = fixture.model.screen else { return XCTFail("not full screen") }
    XCTAssertEqual(fixture.model.trail, ["multiview", "player"])
    XCTAssertEqual(player.video.id, "v2")
    XCTAssertTrue(player.player === fixture.model.multiview?.tile("v2")?.player, "a new player was made")
    XCTAssertEqual(fixture.bin.players.count, 3)
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertNil(fixture.model.multiview?.fullScreenID)
    XCTAssertNil(fixture.model.alert)
    XCTAssertEqual(fixture.openPlayers, 3, "a player closed on the way back")
  }

  func testChoosingARecordingFromAFullScreenTileKeepsTheSplitPausedUnderTheNewPlayer() async throws {
    let fixture = try await inTheSplit()
    let pictures = fixture.bin.players
    fixture.model.openTile("v1")
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    XCTAssertNotNil(fixture.model.multiview)
    XCTAssertEqual(fixture.openPlayers, 4, "the three pictures and the new player")
    XCTAssertTrue(pictures.allSatisfy { !$0.wantsToPlay }, "a picture kept playing under the new player")
    guard case let .player(model) = fixture.model.screen else { return XCTFail("not playing") }
    XCTAssertEqual(model.video.id, Video.recorded.id)
    XCTAssertEqual(fixture.model.trail, ["multiview", "player"], "leaving the new player returns to the split")
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.openPlayers, 3)
    XCTAssertTrue(pictures.allSatisfy(\.wantsToPlay), "a picture stayed paused after Back")
  }

  func testTenRoundsOfOpeningFullScreenAndBackNeverHoldMoreThanFourPlayersAndLeaveNone() async throws {
    let fixture = try await inTheSplit(5)
    var most = fixture.openPlayers
    for round in 1 ... 10 {
      fixture.model.handle(.multiview(.live(soundOn: nil)))
      fixture.model.openTile("v\(round % 4 + 1)")
      most = max(most, fixture.openPlayers)
      fixture.model.handle(.leavePlayer(alert: nil))
      most = max(most, fixture.openPlayers)
      fixture.model.handle(.gallery(focus: nil))
      XCTAssertEqual(fixture.openPlayers, 0, "round \(round) left a player open in the list")
    }
    XCTAssertEqual(most, 4)
  }

  func testBackFromATileInFullScreenReturnsToTheSplitAndTheNextOneLeavesIt() async throws {
    let fixture = try await inTheSplit()
    fixture.model.openTile("v2")
    fixture.model.backPressed()
    let returned = await waitUntil { fixture.model.screen.name != "player" }
    XCTAssertTrue(returned, "Back left the full screen open")
    XCTAssertEqual(fixture.model.screen.name, "multiview", "Back from full screen left the split")
    XCTAssertEqual(fixture.model.multiview?.soundID, "v2")
    XCTAssertEqual(fixture.openPlayers, 3)
    fixture.model.backPressed()
    XCTAssertEqual(fixture.model.screen.name, "gallery", "Back from the split did not show the list")
    XCTAssertEqual(fixture.openPlayers, 0)
  }

  func testAPressOnATileCountsAsTheViewerActing() async throws {
    let fixture = try await inTheSplit()
    fixture.model.viewerActed = false
    fixture.model.openTile("v1")
    XCTAssertTrue(fixture.model.viewerActed)
  }

  func testThePlayersButtonStartsTheSplitWithThatVideoFirst() async throws {
    let fixture = try await inTheSplit()
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.handle(.multiview(.with(.recorded)))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.model.multiview?.tiles.first?.id, Video.recorded.id)
    XCTAssertEqual(fixture.model.multiview?.soundID, Video.recorded.id)
    XCTAssertEqual(fixture.openPlayers, fixture.model.multiview?.tiles.count)
  }

  func testNothingLiveAndNoVideoGoesToTheList() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.multiview(.live(soundOn: nil)))
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertNil(fixture.model.multiview)
  }

  func testReturningKeepsTheSplitWhileSomethingIsStillLive() async throws {
    let fixture = try await inTheSplit(2)
    let players = fixture.bin.players
    fixture.model.scenePhaseChanged(.background)
    XCTAssertTrue(players.allSatisfy { !$0.wantsToPlay }, "a picture kept playing in the background")
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil { players.allSatisfy(\.wantsToPlay) }
    XCTAssertTrue(ok, "the pictures did not start again")
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.bin.players.count, 2)
  }

  func testReturningAfterTwoBroadcastsEndedWhileAwayKeepsTheSplitWhileOneCanStillPlay() async throws {
    let fixture = try await inTheSplit(2)
    let players = fixture.bin.players
    for player in players { player.seekableRange = 100 ... 300 }
    fixture.model.scenePhaseChanged(.background)
    fixture.serve(Feed.data([Feed.video("v1"), Feed.video("v2")]))
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil { !fixture.model.isReturning }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.openPlayers, 2)
    let tiles = try XCTUnwrap(fixture.model.multiview?.tiles)
    XCTAssertTrue(tiles.allSatisfy { [.opening, .playing].contains($0.phase) }, "\(tiles.map(\.phase))")
    XCTAssertTrue(tiles.allSatisfy { !$0.playback.isOver }, "a picture reports the broadcast as over")
    XCTAssertTrue(players.allSatisfy(\.wantsToPlay))
    XCTAssertEqual(players.map(\.seekTargets), [[300], [300]], "each picture goes to the end of what it has")
    try fake(fixture, "v1").send(.ended)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "multiview", "the split closed while one picture could still play")
    try fake(fixture, "v2").send(.ended)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertNil(fixture.model.multiview)
  }

  func testAwayTwiceAndAwayAgainBeforeTheCatalogAnsweredResumesEachPictureOnce() async throws {
    let fixture = try await inTheSplit(2)
    let players = fixture.bin.players
    for player in players { player.seekableRange = 0 ... 100 }
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.background)
    fixture.fetcher.reply(.hang)
    fixture.model.scenePhaseChanged(.active)
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    fixture.answer(Feed.data([Feed.video("v1"), Feed.video("v2")]))
    let ok = await waitUntil { !fixture.model.isReturning }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(players.map(\.seekTargets.count), [1, 1], "a picture was resumed more than once")
    XCTAssertEqual(fixture.openPlayers, 2)
  }

  func testBackFromFullScreenWhileTheReturnWaitsStillStartsEveryPicture() async throws {
    let fixture = try await inTheSplit(2)
    let players = fixture.bin.players
    fixture.model.openTile("v1")
    guard case let .player(player) = fixture.model.screen else { return XCTFail("not full screen") }
    fixture.model.scenePhaseChanged(.background)
    player.scenePhaseChanged(.background)
    XCTAssertFalse(players[0].wantsToPlay, "the full screen video kept playing in the background")
    fixture.fetcher.reply(.hang)
    fixture.model.scenePhaseChanged(.active)
    fixture.model.handle(.leavePlayer(alert: nil))
    fixture.answer(Feed.data((1 ... 2).map { Feed.live("v\($0)", minutesAgo: Double($0) * 10) }))
    let ok = await waitUntil { players.allSatisfy(\.wantsToPlay) }
    XCTAssertTrue(ok, "a picture stayed paused")
    XCTAssertEqual(fixture.model.screen.name, "multiview")
  }

  func testTheLastPictureEndingWhileFullScreenLeavesForTheListAndNotForADeadSplit() async throws {
    let fixture = try await inTheSplit(2)
    try fake(fixture, "v2").send(.ended)
    await settle()
    fixture.model.openTile("v1")
    try fake(fixture, "v1").send(.ended)
    await settle()
    fixture.model.handle(.leavePlayer(alert: nil))
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertNil(fixture.model.multiview)
    XCTAssertEqual(fixture.openPlayers, 0)
  }

  func testAFullScreenLiveVideoPlaysAtTheLiveEdgeAgainAfterTheBackground() async throws {
    let fixture = try await inTheSplit(2)
    let lent = try fake(fixture, "v1")
    lent.seekableRange = 100 ... 300
    fixture.model.openTile("v1")
    guard case let .player(player) = fixture.model.screen else { return XCTFail("not full screen") }
    fixture.model.scenePhaseChanged(.background)
    player.scenePhaseChanged(.background)
    XCTAssertFalse(lent.wantsToPlay, "the full screen video kept playing in the background")
    fixture.model.scenePhaseChanged(.active)
    player.scenePhaseChanged(.active)
    let ok = await waitUntil { lent.seekTargets.last == 300 && lent.wantsToPlay }
    XCTAssertTrue(ok, "the full screen video stayed paused")
    XCTAssertTrue(try fake(fixture, "v2").wantsToPlay)
    XCTAssertEqual(fixture.model.screen.name, "player")
  }

  func testAPressDuringTheReturnStillStartsTheSplitWhenNothingIsLiveAfterward() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.multiview(.with(.recorded)))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    fixture.model.scenePhaseChanged(.background)
    XCTAssertEqual(fixture.model.multiview?.isInBackground, true)
    fixture.fetcher.reply(.hang)
    fixture.model.scenePhaseChanged(.active)
    fixture.model.openTile(Video.recorded.id)
    XCTAssertTrue(try XCTUnwrap(fixture.bin.players.first).wantsToPlay, "the pressed video stayed paused")
    fixture.answer(Feed.data([Feed.video("old")]))
    let ok = await waitUntil { fixture.model.multiview?.isInBackground == false }
    XCTAssertTrue(ok, "the split stayed paused")
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertTrue(try XCTUnwrap(fixture.bin.players.first).wantsToPlay, "the video stayed paused after Back")
  }

  func testAnAddressTheRedirectCheckClosedStaysClosedWhenATileGoesFullScreen() async throws {
    let fixture = try AppFixture(featureTypes: [Reconnecting.self], test: self)
    var recording = Feed.video("rec")
    recording["captionedStreamUrl"] = "\(Feed.root)/v1/media/rec/captioned.m3u8"
    fixture.serve(Feed.data([recording]))
    fixture.model.start()
    let listed = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(listed)
    let video = try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == "rec" })
    fixture.model.handle(.multiview(.with(video)))
    let first = try XCTUnwrap(fixture.bin.players.first)
    XCTAssertEqual(first.loaded?.url, video.captionedStreamURL)
    first.send(.firstFrame)
    await settle()
    first.send(.failed(StreamPlayer.redirectFailure))
    let opened = await waitUntil { fixture.bin.players.count == 2 && fixture.bin.players[1].loaded != nil }
    XCTAssertTrue(opened)
    let second = fixture.bin.players[1]
    XCTAssertEqual(second.loaded?.url, video.streamURL)
    second.send(.ready)
    await settle()
    second.send(.firstFrame)
    await settle()
    fixture.model.openTile("rec")
    guard case let .player(model) = fixture.model.screen else { return XCTFail("not full screen") }
    model.start()
    second.fail("down")
    let retried = await waitUntil { fixture.bin.players.count == 3 && fixture.bin.players[2].loaded != nil }
    XCTAssertTrue(retried)
    XCTAssertEqual(fixture.bin.players.last?.loaded?.url, video.streamURL)
  }
}
