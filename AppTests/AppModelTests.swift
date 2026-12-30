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
    fixture.serve(Feed.data([Feed.video("old"), Feed.video("older")]))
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

  func testTwoOrMoreLiveOpenTheSplitWithTheNewestHeard() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data((1 ... 5).map { Feed.live("v\($0)", minutesAgo: Double($0) * 10) }))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "multiview" }
    XCTAssertTrue(ok)
    XCTAssertEqual(fixture.model.multiview?.tiles.map(\.id), ["v1", "v2", "v3", "v4"])
    XCTAssertEqual(fixture.model.multiview?.soundID, "v1")
    XCTAssertEqual(fixture.bin.players.count, 4)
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
    guard case let .player(first) = fixture.model.screen else { return XCTFail("not playing") }
    fixture.answer(Feed.data([Feed.live("now")]))
    ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    guard case let .player(second) = fixture.model.screen else { return XCTFail("left the player") }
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
    XCTAssertEqual(fixture.model.trail, ["player"])
    XCTAssertNil(fixture.model.openingStill)
    fixture.model.handle(.leavePlayer(alert: nil))
    guard case .gallery = fixture.model.screen else { return XCTFail("not in the list") }
    let focus = fixture.model.returnFocus
    XCTAssertEqual(focus, .video(Video.recorded.id))
    XCTAssertTrue(fixture.bin.players.allSatisfy(\.isClosed), "a player stayed open in the list")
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
    fixture.model.handle(.watch(.live, WatchOptions()))
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    XCTAssertEqual(fixture.bin.closedBeforeEachNewPlayer, [true, true])
    XCTAssertEqual(fixture.model.trail, ["allVideos", "player"])
  }

  func testARequestFromThePlayerIsCarriedOutOnALaterTurnAndAStaleOneIsIgnored() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    guard case let .player(first) = fixture.model.screen else { return XCTFail("not playing") }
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
      (AppRequest.settings, "settings"), (.search, "search"), (.allVideos, "allVideos"),
      (.countdown(launchID: "l"), "countdown"),
      (.gallery(focus: .nextLaunch), "gallery"),
    ] {
      fixture.model.handle(request)
      XCTAssertEqual(fixture.model.screen.name, name)
    }
  }

  func testAPlayerStartsAsItIsOpenedAndOneLeftAtOnceLeavesNothing() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    let video = try XCTUnwrap(fixture.catalog.state.catalog?.videos.first)
    fixture.model.handle(.watch(video, WatchOptions()))
    weak var opened: PlayerModel?
    if case let .player(model) = fixture.model.screen { opened = model }
    XCTAssertNotNil(opened)
    let player = try XCTUnwrap(fixture.bin.players.last)
    XCTAssertNotNil(player.loaded, "nothing was loaded before the page appeared")

    fixture.model.show(.gallery)
    await settle()
    XCTAssertTrue(player.isClosed)
    XCTAssertFalse(player.wantsToPlay)
    XCTAssertNil(opened, "the player model stayed in memory")
  }
}
