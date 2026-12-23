import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class AppModelTests: XCTestCase {
  typealias Feed = ManifestFeed

  // MARK: Opening

  func testNothingPlayingOpensTheListAndPlaysNothing() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.video("old"), Feed.video("clip", kind: "posted-video")]))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    XCTAssertEqual(fixture.model.history, ["opening", "gallery"])
    XCTAssertTrue(fixture.bin.players.isEmpty)
  }

  func testOneLiveOpensThePlayerUnderTheStillAndTheListNeverShows() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.video("old"), Feed.live("now")]))
    fixture.model.start()
    var ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    XCTAssertEqual(fixture.model.openingStill?.id, "now")
    XCTAssertEqual(fixture.bin.players.count, 1)
    XCTAssertNotNil(fixture.bin.players[0].loaded, "the video did not start under the still")
    fixture.bin.players[0].send(.firstFrame)
    ok = await waitUntil { fixture.model.openingStill == nil }
    XCTAssertTrue(ok)
    XCTAssertEqual(fixture.model.history, ["opening", "player"])
  }

  func testTheStillGoesWhenTheVideoFailsOrEndsBeforeItsFirstFrame() async throws {
    for event in [PlaybackEvent.failed("no"), .ended] {
      let fixture = try AppFixture(test: self)
      fixture.serve(Feed.data([Feed.live("now")]))
      fixture.model.start()
      var ok = await waitUntil { fixture.model.openingStill != nil }
      XCTAssertTrue(ok)
      fixture.bin.players[0].send(event)
      ok = await waitUntil { fixture.model.openingStill == nil }
      XCTAssertTrue(ok, "\(event)")
    }
  }

  func testTwoOrMoreLiveOpenTheNewestInThePlayerUntilTheSplitExists() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data((1 ... 5).map { Feed.live("v\($0)", minutesAgo: Double($0) * 10) }))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    XCTAssertEqual(fixture.model.openingStill?.id, "v1")
    XCTAssertEqual(fixture.bin.players.count, 1)
  }

  func testAnAnswerAtFiveSecondsStartsTheLiveVideoWhenNothingWasPressed() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    await fixture.advance(by: 3)
    var ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the saved copy was not used at 3 seconds")
    await fixture.advance(by: 2)
    fixture.answer(Feed.data([Feed.live("now")]))
    ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    XCTAssertEqual(fixture.model.history, ["opening", "gallery", "player"])
  }

  func testAnAnswerAtFiveSecondsLeavesTheListAloneAfterAPress() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    await fixture.advance(by: 3)
    var ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    await fixture.advance(by: 1)
    fixture.model.pressed()
    await fixture.advance(by: 1)
    fixture.answer(Feed.data([Feed.live("now")]))
    ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(fixture.model.history, ["opening", "gallery"])
  }

  func testAPressBeforeTheFirstAnswerDoesNotStopTheLiveVideoFromOpening() async throws {
    let fixture = try AppFixture(test: self)
    try await fixture.startHanging(sleepers: 2)
    await fixture.advance(by: 1)
    fixture.model.pressed()
    await fixture.advance(by: 4)
    fixture.answer(Feed.data([Feed.live("now")]))
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
  }

  func testALateAnswerOnlyChangesTheList() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    await fixture.advance(by: 3)
    await fixture.advance(by: 7)
    var ok = await fixture.waitForSleepers(1)
    XCTAssertTrue(ok, "the request did not give up at 10 seconds")
    fixture.serve(Feed.data([Feed.live("now")]))
    await fixture.advance(by: 60)
    ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(fixture.model.history, ["opening", "gallery"])
  }

  func testNothingSavedAndNoAnswerShowsNearBlackThenTheMessageAtTenSeconds() async throws {
    let fixture = try AppFixture(test: self)
    try await fixture.startHanging(sleepers: 2)
    await fixture.advance(by: 9.9)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "opening")
    await fixture.advance(by: 0.1)
    let ok = await waitUntil { fixture.model.screen.name == "trouble" }
    XCTAssertTrue(ok)
  }

  func testTheSavedCopyOpensTheLiveVideoItNamesAndAFreshAnswerLeavesItAlone() async throws {
    let saved = Feed.data([Feed.live("now")], generatedAt: "2026-12-23T19:59:50Z")
    let fixture = try AppFixture(saved: saved, test: self)
    try await fixture.startHanging(sleepers: 3)
    await fixture.advance(by: 3)
    var ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    guard case let .player(first, _) = fixture.model.screen else { return XCTFail("not playing") }
    fixture.answer(Feed.data([Feed.live("now")]))
    ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    guard case let .player(second, _) = fixture.model.screen else { return XCTFail("left the player") }
    XCTAssertTrue(first === second)
    XCTAssertEqual(fixture.bin.players.count, 1)
  }

  func testWithoutAConnectionTheSavedListOpensOrTheMessageShows() async throws {
    let withCopy = try AppFixture(online: false, saved: Feed.data([Feed.video("old")]), test: self)
    withCopy.model.start()
    var ok = await waitUntil { withCopy.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    let bare = try AppFixture(online: false, test: self)
    bare.model.start()
    ok = await waitUntil { bare.model.screen.name == "trouble" }
    XCTAssertTrue(ok)
  }

  // MARK: Requests

  func testWatchingFromTheListAndLeavingReturnsToItWithFocusOnThatVideo() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    guard case let .player(_, origin) = fixture.model.screen else { return XCTFail("not playing") }
    XCTAssertEqual(origin, .gallery)
    XCTAssertNil(fixture.model.openingStill)
    fixture.model.handle(.leavePlayer(alert: nil))
    guard case let .gallery(focus) = fixture.model.screen else { return XCTFail("not in the list") }
    XCTAssertEqual(focus, .video(Video.recorded.id))
    XCTAssertTrue(fixture.bin.players.allSatisfy(\.isClosed), "a player stayed open in the list")
  }

  func testLeavingFromABorrowedPlayerReturnsToTheSplit() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.show(.multiview(.live(soundOn: nil)))
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    guard case let .player(_, origin) = fixture.model.screen else { return XCTFail("not playing") }
    XCTAssertEqual(origin, .multiview)
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
  }

  func testAnAlertShowsOverTheScreenTheViewerLandsOn() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.handle(.leavePlayer(alert: .cannotPlay(.recorded)))
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    guard case let .cannotPlay(video) = fixture.model.alert else { return XCTFail("no alert") }
    XCTAssertEqual(video.id, Video.recorded.id)
  }

  func testAnotherVideoStartsOnlyAfterTheOldPlayerClosedAndKeepsTheFirstPlaceToReturnTo() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.show(.allVideos)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.handle(.watch(.live, WatchOptions()))
    XCTAssertEqual(fixture.bin.closedBeforeEachNewPlayer, [true, true])
    guard case let .player(_, origin) = fixture.model.screen else { return XCTFail("not playing") }
    XCTAssertEqual(origin, .allVideos)
  }

  func testARequestFromThePlayerIsCarriedOutOnALaterTurnAndAStaleOneIsIgnored() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    guard case let .player(first, _) = fixture.model.screen else { return XCTFail("not playing") }
    first.request(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.screen.name, "player", "the request was carried out inside the caller")
    var ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    fixture.model.handle(.watch(.live, WatchOptions()))
    first.request(.leavePlayer(alert: nil))
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "player", "a closed player's request left the new one")
    ok = fixture.bin.players.count == 2
    XCTAssertTrue(ok)
  }

  func testEveryOtherRequestShowsItsScreen() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    for (request, name) in [
      (AppRequest.settings, "settings"), (.allVideos, "allVideos"), (.countdown(launchID: "l"), "countdown"),
      (.gallery(focus: .nextLaunch), "gallery"),
    ] {
      fixture.model.handle(request)
      XCTAssertEqual(fixture.model.screen.name, name)
    }
  }

  // MARK: Returning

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

  func testReturningWithNothingLiveShowsTheListFocusedOnTheVideoThatWasOpen() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    guard case let .gallery(focus) = fixture.model.screen else { return XCTFail("not in the list") }
    XCTAssertEqual(focus, .video(Video.recorded.id))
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
}
