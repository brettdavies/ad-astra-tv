import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewLiveLineTests: XCTestCase {
  private func started(_ count: Int = 2) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    await rig.publish(live: count)
    return rig
  }

  private func goesLive(_ rig: MultiviewRig, _ ids: [(String, Double)], showing count: Int = 2) async {
    let fresh = ids.map { rig.live($0.0, minutes: $0.1) }
    await rig.publish((fresh + rig.entries(live: count)).sorted { $0.age < $1.age })
  }

  func testABroadcastGoingLiveShowsOneLineAndMovesNeitherFocusNorSound() async throws {
    let rig = try await started()
    let request = rig.model.focusRequest
    await goesLive(rig, [("new", 0.5)])
    XCTAssertEqual(rig.model.liveLine, LiveLine(videoID: "new", words: TileWords.liveLine("Title new")))
    XCTAssertEqual(rig.spoken.last, TileWords.liveLine("Title new"))
    XCTAssertEqual(rig.model.focusRequest, request)
    XCTAssertEqual(rig.model.soundID, "v1")
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2"])
    XCTAssertFalse(rig.model.controls.isOpen)
  }

  func testTheLineLeavesAfterFifteenSeconds() async throws {
    let rig = try await started()
    await goesLive(rig, [("new", 0.5)])
    await rig.advance(14.9)
    XCTAssertNotNil(rig.model.liveLine)
    await rig.advance(0.2)
    XCTAssertNil(rig.model.liveLine)
  }

  func testWithVoiceOverTheLineStays() async throws {
    let rig = try await started()
    rig.holdsTimers = true
    await goesLive(rig, [("new", 0.5)])
    await rig.advance(60)
    XCTAssertNotNil(rig.model.liveLine)
  }

  func testSeveralGoingLiveTogetherNameTheNewest() async throws {
    let rig = try await started()
    await goesLive(rig, [("older", 0.8), ("newest", 0.2), ("middle", 0.5)])
    XCTAssertEqual(rig.model.liveLine?.videoID, "newest")
  }

  func testOpeningTheControlsWhileTheLineShowsPutsThatBroadcastFirstInTheRowAndFocusedAndClearsTheLine() async throws {
    let rig = try await started()
    await goesLive(rig, [("x", 5)])
    await goesLive(rig, [("x", 5), ("y", 10)])
    XCTAssertEqual(rig.model.liveLine?.videoID, "y")
    rig.model.downPressed(on: "v2")
    XCTAssertNil(rig.model.liveLine)
    XCTAssertEqual(rig.model.controls.row.prefix(3).map(\.id), ["y", "x", "old1"])
    XCTAssertEqual(rig.model.focusRequest?.target, .row("y"))
  }

  func testSelectingTheNewBroadcastAddsItAndFillsTheNextSpace() async throws {
    let rig = try await started()
    await goesLive(rig, [("new", 5)])
    rig.model.downPressed(on: "v2")
    try rig.model.add(XCTUnwrap(rig.model.controls.row.first))
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2", "new"])
    XCTAssertEqual(rig.openPlayers, 3)
  }

  func testWithTheControlsOpenNoLineShowsAndTheBroadcastIsInTheRow() async throws {
    let rig = try await started()
    rig.model.downPressed(on: "v2")
    await goesLive(rig, [("new", 0.5)])
    XCTAssertNil(rig.model.liveLine)
    XCTAssertEqual(rig.model.controls.row.first?.id, "new")
  }

  func testNoLineShowsWhileAPictureIsFullScreen() async throws {
    let rig = try await started()
    _ = rig.model.enterFullScreen("v1")
    await goesLive(rig, [("new", 0.5)])
    XCTAssertNil(rig.model.liveLine)
  }

  func testWithFourPicturesALiveBroadcastIsOnlyAnnouncedAsLive() async throws {
    let rig = try await started(4)
    await goesLive(rig, [("new", 0.5)], showing: 4)
    XCTAssertEqual(rig.model.liveLine?.words, TileWords.liveLine("Title new", canAdd: false))
    XCTAssertEqual(rig.spoken.last, "Title new is live.")
  }

  func testWithTwoPicturesALiveBroadcastStillAsksForDownToAddIt() async throws {
    let rig = try await started(2)
    await goesLive(rig, [("new", 0.5)], showing: 2)
    XCTAssertEqual(rig.model.liveLine?.words, "Title new is live. Press Down to add it.")
  }
}
