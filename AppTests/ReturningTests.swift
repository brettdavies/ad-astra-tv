import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class ReturningTests: XCTestCase {
  typealias Feed = ManifestFeed

  func testReturningWithALiveVideoWhileARecordingWasPausedStartsTheLiveVideo() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.scenePhaseChanged(.background)
    fixture.serve(Feed.data([Feed.live("now")]))
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil { fixture.model.openingStill?.id == "now" }
    XCTAssertTrue(ok)
    XCTAssertEqual(fixture.bin.players.count, 2)
    XCTAssertTrue(fixture.bin.players[0].isClosed)
  }

  func testReturningToALiveVideoStillLiveKeepsItAndJumpsToTheLiveEdge() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.live("now")]))
    fixture.model.start()
    var ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    guard case let .player(before, _) = fixture.model.screen else { return XCTFail("not playing") }
    let player = fixture.bin.players[0]
    player.seekableRange = 100 ... 300
    player.state = .playing
    fixture.model.scenePhaseChanged(.background)
    XCTAssertEqual(player.state, .paused, "the video kept playing in the background")
    fixture.model.scenePhaseChanged(.active)
    ok = await waitUntil { player.seekTargets.last == 300 }
    XCTAssertTrue(ok)
    XCTAssertEqual(player.state, .playing)
    guard case let .player(after, _) = fixture.model.screen else { return XCTFail("left the player") }
    XCTAssertTrue(before === after)
    XCTAssertEqual(fixture.bin.players.count, 1)
  }

  func testReturningWithNothingLiveKeepsARecordingOpenAndPausedAtItsPlace() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    guard case let .player(before, _) = fixture.model.screen else { return XCTFail("not playing") }
    let player = fixture.bin.players[0]
    player.position = 30
    before.scenePhaseChanged(.background)
    player.play()

    await fixture.awayAndBack()
    before.scenePhaseChanged(.active)

    guard case let .player(after, _) = fixture.model.screen else {
      return XCTFail("the video was closed; the screen is \(fixture.model.screen.name)")
    }
    XCTAssertTrue(before === after)
    XCTAssertFalse(player.isClosed)
    XCTAssertFalse(player.wantsToPlay, "the video plays by itself")
    XCTAssertEqual(player.position, 30)
    XCTAssertTrue(player.seekTargets.isEmpty, "the video was moved from its place")
  }

  func testReturningAfterTheLiveVideoEndedShowsTheListFocusedOnItAndSaysSoWithinTheHour() async throws {
    for (away, title) in [(60.0, "\(Video.live.shortName) has ended"), (3601, nil)] {
      let fixture = try await AppFixture.inTheList(test: self)
      fixture.model.handle(.watch(.live, WatchOptions()))
      fixture.model.scenePhaseChanged(.background)
      await fixture.advance(by: away)
      fixture.model.scenePhaseChanged(.active)
      let done = await waitUntil { !fixture.model.isReturning }
      XCTAssertTrue(done, "the return did not finish")
      await settle()
      guard case let .gallery(focus) = fixture.model.screen else { return XCTFail("not in the list") }
      XCTAssertEqual(focus, .video(Video.live.id))
      XCTAssertEqual(fixture.model.alert?.title, title, "after \(away) s away")
    }
  }

  func testReturningWithoutAConnectionLeavesTheScreenAlone() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.reachability.set(isOnline: false)
    let noticed = await waitUntil { if case .noConnection = fixture.catalog.state { true } else { false } }
    XCTAssertTrue(noticed)
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "player")
  }

  func testARequestMadeWhileTheReturnWaitsIsNotUndone() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.scenePhaseChanged(.background)
    fixture.fetcher.reply(.hang)
    fixture.model.scenePhaseChanged(.active)
    let waiting = await waitUntil { fixture.fetcher.pendingRequests == 1 }
    XCTAssertTrue(waiting)
    fixture.model.handle(.leavePlayer(alert: nil))
    fixture.answer(Feed.data([Feed.live("now"), Feed.video("old")]))
    let returned = await waitUntil { !fixture.model.isReturning }
    XCTAssertTrue(returned)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "gallery", "the return rules replaced what the viewer chose")
    XCTAssertEqual(fixture.bin.players.count, 1)
  }

  func testReturningWithNothingLiveKeepsFourRecordingsOnTheSamePlayersAtTheirPlaces() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 4, test: self)
    let split = try XCTUnwrap(fixture.model.multiview)
    let players = fixture.bin.players
    for (index, player) in players.enumerated() { player.position = Double(index + 1) * 100 }
    split.moved(to: "old3")
    let sound = split.soundID
    let focus = split.focusRequest?.target

    await fixture.awayAndBack()

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertTrue(fixture.model.multiview === split)
    XCTAssertEqual(fixture.bin.players.count, 4, "a new player was opened")
    XCTAssertTrue(players.allSatisfy { !$0.isClosed && $0.wantsToPlay })
    XCTAssertEqual(players.map(\.position), [100, 200, 300, 400])
    XCTAssertTrue(players.allSatisfy(\.seekTargets.isEmpty), "a picture was moved from its place")
    XCTAssertEqual(split.soundID, sound)
    XCTAssertEqual(split.soundID, "old3")
    XCTAssertEqual(split.focusRequest?.target, focus)
  }

  func testReturningWithNothingLiveKeepsAPausedPicturePausedAndTheControlsAsTheyWere() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 2, test: self)
    let split = try XCTUnwrap(fixture.model.multiview)
    split.moved(to: "old2")
    split.togglePlayPause()
    split.downPressed(on: "old2")
    XCTAssertTrue(split.controls.isOpen)

    await fixture.awayAndBack()

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertFalse(fixture.bin.players[1].wantsToPlay, "the paused picture played")
    XCTAssertTrue(fixture.bin.players[0].wantsToPlay)
    XCTAssertTrue(split.controls.isOpen, "the controls closed")
  }

  func testReturningFromARecordingOverTheSplitClosesItsPlayerAndPlaysTheSplit() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 4, test: self)
    let four = fixture.bin.players
    fixture.model.openTile("old1")
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    XCTAssertEqual(fixture.bin.players.count, 5)

    await fixture.awayAndBack()

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertTrue(fixture.bin.players[4].isClosed, "the recording's player stayed open")
    XCTAssertEqual(fixture.bin.players.filter { !$0.isClosed }.count, 4)
    XCTAssertTrue(four.allSatisfy(\.wantsToPlay))
    XCTAssertEqual(fixture.model.multiview?.soundID, "old1")
  }

  func testReturningFromAPlayingPictureInFullScreenShowsTheSplitWithItPlayingAndTheSoundOnIt() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 2, test: self)
    try await awayInFullScreen("old2", paused: false, in: fixture)

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.model.multiview?.soundID, "old2")
    XCTAssertEqual(fixture.model.multiview?.focusRequest?.target, .tile("old2"))
    XCTAssertTrue(fixture.bin.players.allSatisfy { !$0.isClosed && $0.wantsToPlay })
  }

  func testReturningFromAPausedPictureInFullScreenKeepsItPausedAndPlaysTheOther() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 2, test: self)
    try await awayInFullScreen("old2", paused: true, in: fixture)

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertFalse(fixture.bin.players[1].wantsToPlay, "the paused picture played")
    XCTAssertTrue(fixture.bin.players[0].wantsToPlay)
  }

  func testReturningWithSomethingLiveStartsItAsBefore() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 2, test: self)
    fixture.model.scenePhaseChanged(.background)
    fixture.serve(Feed.data([Feed.live("now"), Feed.video("old1"), Feed.video("old2")]))
    fixture.model.scenePhaseChanged(.active)
    let started = await waitUntil { fixture.model.multiview?.tile("now") != nil || fixture.model.openingStill?.id == "now" }
    XCTAssertTrue(started, "the live video did not start: \(fixture.model.screen.name)")
  }

  func testReturningWithEveryPictureEndedUnderAPlayerLeavesTheSplitAsBefore() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 2, test: self)
    let pictures = fixture.bin.players
    fixture.model.openTile("old1")
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    for picture in pictures { picture.send(.ended) }
    await settle()

    await fixture.awayAndBack()

    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertNil(fixture.model.multiview)
    XCTAssertEqual(fixture.bin.players.filter { !$0.isClosed }.count, 0)
  }

  func testReturningWithoutAConnectionKeepsThePictures() async throws {
    let fixture = try await AppFixture.inASplit(ofRecordings: 2, test: self)
    fixture.reachability.set(isOnline: false)
    let noticed = await waitUntil { if case .noConnection = fixture.catalog.state { true } else { false } }
    XCTAssertTrue(noticed)

    await fixture.awayAndBack()

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertTrue(fixture.bin.players.allSatisfy { !$0.isClosed && $0.wantsToPlay })
  }

  private func awayInFullScreen(_ id: String, paused: Bool, in fixture: AppFixture) async throws {
    fixture.model.openTile(id)
    guard case let .player(model, _) = fixture.model.screen else { return XCTFail("not full screen") }
    if paused { model.player.pause() }
    model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    model.scenePhaseChanged(.active)
    if !paused { model.player.play() }
    let done = await waitUntil { !fixture.model.isReturning }
    XCTAssertTrue(done, "the return did not finish")
    await settle()
  }
}
