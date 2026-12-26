import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewTroubleTests: XCTestCase {
  private func started(_ count: Int = 4) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    return rig
  }

  func testAFailedTileOpensOneSecondPlayerAndNoOtherTileIsTouched() async throws {
    let rig = try await started()
    let others = ["v2", "v3", "v4"].map(rig.fake)
    rig.fake("v1").fail("down")
    let second = await rig.candidate(5)
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)
    XCTAssertEqual(second.loaded?.url, rig.tile("v1").video.streamURL)
    XCTAssertTrue(second.isMuted)
    XCTAssertEqual(second.maximumHeight, 1080, "the second player loaded with no height limit")
    XCTAssertEqual(second.forwardBuffer, 10, "the second player loaded with no buffer limit")
    XCTAssertEqual(rig.made.all.count, 5)
    for other in others {
      XCTAssertFalse(other.isClosed)
      XCTAssertEqual(other.state, .playing)
    }
    XCTAssertEqual(rig.model.tiles.map(\.phase), [.reconnecting, .playing, .playing, .playing])
  }

  func testTheSecondPlayerReplacesTheFirstKeepsTheSoundAndTheDropEndsAtItsFirstFrame() async throws {
    let rig = try await started()
    let first = rig.fake("v1")
    first.fail("down")
    let second = await rig.candidate(5)
    second.send(.ready)
    await settle()
    XCTAssertTrue(rig.tile("v1").player === second)
    XCTAssertTrue(first.isClosed)
    XCTAssertTrue(second.wantsToPlay, "the replacement was swapped in paused")
    XCTAssertFalse(second.isMuted)
    XCTAssertTrue(second.hasHighNetworkPriority)
    XCTAssertEqual(second.maximumHeight, 1080)
    XCTAssertEqual(second.forwardBuffer, 10)
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)
    second.send(.firstFrame)
    await settle()
    XCTAssertEqual(rig.tile("v1").phase, .playing)
    XCTAssertEqual(rig.openPlayers, 4)
  }

  func testAStreamThatReturnsAndFailsAgainWaitsOutTheGapAndKeepsTheOneOutage() async throws {
    let rig = try await started()
    rig.fake("v1").fail("down")
    let second = await rig.candidate(5)
    second.send(.ready)
    await settle()
    second.send(.firstFrame)
    await settle()
    XCTAssertEqual(rig.tile("v1").phase, .playing)
    second.fail("down again")
    await settle()
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)
    XCTAssertEqual(rig.made.all.count, 5, "it tried again at once")
    XCTAssertTrue(rig.tile("v1").playback.isRelapsing)
    await rig.tick(5)
    let third = await rig.candidate(6)
    XCTAssertNotNil(third.loaded)
    XCTAssertTrue(WakeLock.shared.reasons.contains("multiview.v1"))
    third.send(.ready)
    await settle()
    third.send(.firstFrame)
    await settle()
    XCTAssertEqual(rig.tile("v1").phase, .playing)
    XCTAssertFalse(WakeLock.shared.reasons.contains("multiview.v1"))
    XCTAssertFalse(rig.tile("v1").isFirstTry, "every return would ask the catalog again")
  }

  func testAFailureAndTheCloseInTheSameStepLeaveNoWakeLock() async throws {
    let rig = try await started()
    rig.fake("v1").fail("down")
    rig.model.close()
    await settle()
    XCTAssertFalse(WakeLock.shared.reasons.contains("multiview.v1"))
    XCTAssertEqual(rig.openPlayers, 0)
  }

  func testTheWakeLockIsHeldWhileATileReconnectsAndReleasedAfter() async throws {
    let rig = try await started()
    let reason = "multiview.v2"
    XCTAssertFalse(WakeLock.shared.reasons.contains(reason))
    rig.fake("v2").fail("down")
    let second = await rig.candidate(5)
    XCTAssertTrue(WakeLock.shared.reasons.contains(reason))
    second.send(.ready)
    await settle()
    second.send(.firstFrame)
    await settle()
    XCTAssertFalse(WakeLock.shared.reasons.contains(reason))
  }

  func testClosingWhileReconnectingReleasesTheWakeLockAndClosesTheSecondPlayer() async throws {
    let rig = try await started()
    rig.fake("v3").fail("down")
    let second = await rig.candidate(5)
    rig.model.close()
    XCTAssertFalse(WakeLock.shared.reasons.contains("multiview.v3"))
    XCTAssertTrue(second.isClosed)
    XCTAssertEqual(rig.openPlayers, 0)
  }

  func testAFailureWhileLentOpensNoSecondPlayerAndTheTileReconnectsOnReturn() async throws {
    let rig = try await started()
    _ = rig.model.enterFullScreen("v1")
    rig.fake("v1").fail("down")
    await rig.tick(15)
    XCTAssertEqual(rig.made.all.count, 4)
    XCTAssertEqual(rig.tile("v1").phase, .playing)
    rig.model.exitFullScreen()
    let second = await rig.candidate(5)
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)
    XCTAssertNotNil(second.loaded)
  }

  func testAFailureWhileLentThatTheFullScreenPlayerRepairedDoesNotDropTheTileOnReturn() async throws {
    let rig = try await started()
    _ = rig.model.enterFullScreen("v1")
    rig.fake("v1").fail("down")
    await settle()
    let repaired = rig.made.make()
    rig.model.playerSwapped(from: rig.fake("v1"), to: repaired)
    rig.model.exitFullScreen()
    await rig.tick(15)
    XCTAssertEqual(rig.made.all.count, 5, "a healthy tile opened a second player")
    XCTAssertEqual(rig.tile("v1").phase, .playing)
    XCTAssertTrue(rig.tile("v1").player === repaired)
  }

  func testAVideoTheCatalogRemovedStopsItsTriesWhileTheOtherKeepsPlaying() async throws {
    let rig = try await started(2)
    await rig.publish([rig.live("v1"), rig.live("v2")])
    rig.fake("v1").fail("down")
    let second = await rig.candidate(3)
    await rig.publish([rig.live("v2")])
    XCTAssertEqual(rig.tile("v1").phase, .cannotPlay)
    XCTAssertTrue(second.isClosed)
    await rig.tick(6)
    XCTAssertEqual(rig.made.all.count, 3)
    XCTAssertEqual(rig.tile("v2").phase, .playing)
  }

  private func captioned(place: Double? = nil) throws -> MultiviewRig {
    var recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    recording.captionedStreamURL = URL(string: PlaybackManifest.address("rec-captioned"))
    let rig = try MultiviewRig(live: MultiviewVideos.live(1), first: recording, test: self)
    if let place { rig.places.save(place, for: "rec") }
    rig.start()
    return rig
  }

  func testACaptionedRecordingThatFailsToStartLoadsItsPlainAddressAtItsSavedPlace() async throws {
    let rig = try captioned(place: 120)
    XCTAssertEqual(rig.fake("rec").loaded?.url, rig.tile("rec").video.captionedStreamURL)
    rig.fake("rec").fail("captions")
    let second = await rig.candidate(3)
    XCTAssertEqual(second.loaded?.url, rig.tile("rec").video.streamURL)
    second.send(.ready)
    await settle()
    XCTAssertTrue(rig.tile("rec").player === second)
    XCTAssertEqual(second.seekTargets, [120])
    XCTAssertTrue(second.wantsToPlay)
  }

  func testACaptionedRecordingWhosePlainAddressAlsoFailsCannotPlay() async throws {
    let rig = try captioned()
    rig.fake("rec").fail("captions")
    let second = await rig.candidate(3)
    second.fail("plain too")
    await settle()
    XCTAssertEqual(rig.tile("rec").phase, .cannotPlay, "a recording that cannot start kept trying")
    XCTAssertTrue(second.isClosed)
    XCTAssertEqual(rig.made.all.count, 3)
  }

  func testAnEndWhileLentEndsTheTileOnReturnAndMovesTheSound() async throws {
    let rig = try await started()
    _ = rig.model.enterFullScreen("v1")
    rig.fake("v1").send(.ended)
    await settle()
    XCTAssertEqual(rig.tile("v1").phase, .playing)
    rig.model.exitFullScreen()
    XCTAssertEqual(rig.tile("v1").phase, .ended)
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v2"), "focus went back to the picture that ended")
    XCTAssertEqual(rig.model.soundID, "v2")
    XCTAssertEqual(rig.unmuted, ["v2"])
  }

  func testAPressOnATileThatIsReconnectingOrEndedDoesNothing() async throws {
    let rig = try await started(3)
    rig.fake("v1").fail("down")
    rig.fake("v2").send(.ended)
    await settle()
    XCTAssertNil(rig.model.enterFullScreen("v1"))
    XCTAssertNil(rig.model.enterFullScreen("v2"))
    XCTAssertNil(rig.model.fullScreenID)
    XCTAssertNotNil(rig.model.enterFullScreen("v3"))
  }

  func testWhenTheOneWithTheSoundEndsTheSoundGoesToTheLastHeardAndItsSpaceStays() async throws {
    let rig = try await started()
    rig.model.moved(to: "v3")
    rig.model.moved(to: "v2")
    rig.fake("v2").send(.ended)
    await settle()
    XCTAssertEqual(rig.model.soundID, "v3")
    XCTAssertEqual(rig.unmuted, ["v3"])
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2", "v3", "v4"])
    XCTAssertEqual(rig.tile("v2").phase, .ended)
  }

  func testWhenEveryPictureHasEndedTheViewerLeaves() async throws {
    let rig = try await started(2)
    rig.fake("v1").send(.ended)
    await settle()
    XCTAssertEqual(rig.allEnded, 0)
    rig.fake("v2").send(.ended)
    await settle()
    XCTAssertEqual(rig.allEnded, 1)
  }

  func testARecordingThatCannotStartCannotPlayAndTheOthersKeepGoing() async throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: recording, test: self)
    rig.start()
    rig.fake("rec").fail("bad")
    await settle()
    XCTAssertEqual(rig.tile("rec").phase, .cannotPlay)
    XCTAssertNil(rig.model.enterFullScreen("rec"))
    XCTAssertEqual(rig.made.all.count, 3)
    XCTAssertEqual(rig.fake("v1").state, .playing)
  }

  func testTwoStallsAcrossTilesWithinAMinuteLowerEveryTileToSevenTwenty() async throws {
    let rig = try await started()
    rig.fake("v1").send(.stalled)
    await settle()
    rig.time.set(now: rig.time.now.addingTimeInterval(59))
    rig.fake("v3").send(.stalled)
    await settle()
    for tile in rig.model.tiles { XCTAssertEqual(rig.fake(tile.id).maximumHeight, 720) }
  }

  func testStallsWhileOneTileIsLentLowerTheOthersNowAndTheLentOneOnReturn() async throws {
    let rig = try await started()
    _ = rig.model.enterFullScreen("v1")
    rig.fake("v2").send(.stalled)
    rig.fake("v3").send(.stalled)
    await settle()
    XCTAssertEqual(rig.fake("v2").maximumHeight, 720)
    XCTAssertNil(rig.fake("v1").maximumHeight)
    rig.model.exitFullScreen()
    XCTAssertEqual(rig.fake("v1").maximumHeight, 720)
  }

  func testAStallOnTheLentTileCountsForNothing() async throws {
    let rig = try await started()
    _ = rig.model.enterFullScreen("v1")
    rig.fake("v1").send(.stalled)
    rig.fake("v1").send(.stalled)
    await settle()
    rig.model.exitFullScreen()
    XCTAssertEqual(rig.fake("v1").maximumHeight, 1080)
  }
}
