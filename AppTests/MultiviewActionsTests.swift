import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewActionsTests: XCTestCase {
  private func started(_ count: Int = 2) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    await rig.publish(live: count)
    return rig
  }

  private func behind(_ rig: MultiviewRig, _ id: String) async {
    rig.fake(id).seekableRange = 50 ... 600
    rig.fake(id).position = 100
    await rig.tick()
  }

  func testWatchLiveSeeksToTheEdgePlaysAndClosesTheControls() async throws {
    let rig = try await started()
    await behind(rig, "v1")
    rig.model.downPressed(on: "v2")
    rig.model.perform(.watchLive)
    let jumped = await waitUntil { rig.fake("v1").seekTargets.last == 600 && rig.fake("v1").wantsToPlay }
    XCTAssertTrue(jumped, "the picture did not go to the live edge")
    XCTAssertFalse(rig.model.controls.isOpen)
  }

  func testWatchFromStartSeeksToTheStartOfWhatCanBeReached() async throws {
    let rig = try await started()
    await behind(rig, "v1")
    rig.model.downPressed(on: "v2")
    rig.model.perform(.watchFromStart)
    let jumped = await waitUntil { rig.fake("v1").seekTargets.last == 50 && rig.fake("v1").wantsToPlay }
    XCTAssertTrue(jumped, "the picture did not go to the start")
  }

  func testPlayFromStartOnARecordingSeeksToZero() async throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: recording, test: self)
    rig.start()
    await settle()
    rig.fake("rec").position = 300
    rig.model.downPressed(on: "v2")
    rig.model.moved(to: "rec")
    rig.model.perform(.playFromStart)
    let jumped = await waitUntil { rig.fake("rec").seekTargets.last == 0 && rig.fake("rec").wantsToPlay }
    XCTAssertTrue(jumped, "the recording did not start over")
  }

  func testTryAgainMakesANewPlayerForThePictureThatWouldNotPlay() async throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: recording, test: self)
    rig.start()
    rig.fake("rec").fail("bad")
    await settle()
    XCTAssertEqual(rig.tile("rec").phase, .cannotPlay)
    XCTAssertFalse(rig.model.pressed("rec"))
    rig.model.performLater(.tryAgain)
    let second = await rig.candidate(4)
    XCTAssertEqual(second.loaded?.url, recording.streamURL)
    XCTAssertEqual(rig.tile("rec").phase, .reconnecting)
    XCTAssertEqual(rig.made.all.count, 4)
    XCTAssertFalse(rig.model.controls.isOpen)
  }

  func testPlayFromStartOnAnEndedBroadcastOpensItsRecordingFromTheBeginningNotAtASavedPlace() async throws {
    let rig = try await started()
    rig.places.save(500, for: "v1")
    await rig.publish(live: 2, ended: ["v1"])
    let first = rig.fake("v1")
    XCTAssertFalse(rig.model.pressed("v1"))
    rig.model.performLater(.playFromStart)
    await settle()
    XCTAssertTrue(first.isClosed)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2"])
    XCTAssertFalse(rig.tile("v1").video.isLive)
    XCTAssertEqual(rig.fake("v1").loaded?.url, URL(string: PlaybackManifest.address("v1-recording")))
    XCTAssertTrue(rig.fake("v1").seekTargets.isEmpty, "the recording started at a saved place")
    XCTAssertTrue(rig.fake("v1").wantsToPlay)
    XCTAssertEqual(rig.made.all.count, 3)
    XCTAssertEqual(rig.openPlayers, 2)
  }

  func testPlayFromStartOnAnEndedBroadcastTakesTheSoundAndAnotherPictureIsLeftAlone() async throws {
    let rig = try await started()
    await rig.publish(live: 2, ended: ["v1"])
    let other = rig.fake("v2")
    XCTAssertFalse(rig.model.pressed("v1"))
    rig.model.perform(.playFromStart)
    XCTAssertEqual(rig.model.soundID, "v1")
    XCTAssertEqual(rig.unmuted, ["v1"])
    XCTAssertFalse(other.isClosed)
    XCTAssertEqual(other.state, .playing)
  }

  func testSelectingAReconnectingPictureOpensItsControlsAndItStillReconnects() async throws {
    let rig = try await started()
    rig.fake("v1").fail("down")
    let second = await rig.candidate(3)
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)

    XCTAssertFalse(rig.model.pressed("v1"), "a press on a reconnecting picture went full screen")

    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.controls.title, "Title v1")
    XCTAssertEqual(rig.model.focusRequest?.target.isInControls, true)
    XCTAssertEqual(rig.spoken.last, TileWords.controlsFor("Title v1"))
    second.send(.ready)
    await settle()
    second.send(.firstFrame)
    await settle()
    XCTAssertEqual(rig.tile("v1").phase, .playing)
  }
}
