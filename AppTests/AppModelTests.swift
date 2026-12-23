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
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "player")
  }

  func testALinkOpenedWhileReturningWinsOverTheReturnRules() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.scenePhaseChanged(.background)
    fixture.serve(Feed.data([Feed.live("now"), Feed.video("old")]))
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://video/old")))
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    let landed = await waitUntil {
      if case let .player(model, _) = fixture.model.screen { model.video.id == "old" } else { false }
    }
    XCTAssertTrue(landed)
    XCTAssertNil(fixture.model.openingStill)
  }

  // MARK: Links

  private func linked(_ link: String, _ videos: [[String: Any]], launches: [[String: Any]] = []) async throws
    -> AppFixture
  {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data(videos, launches: launches))
    fixture.model.start()
    let ok = await waitUntil { fixture.catalogIsFresh && fixture.model.screen.name != "opening" }
    XCTAssertTrue(ok)
    fixture.model.handle(url: URL(string: link)!)
    await settle()
    return fixture
  }

  private func playing(_ fixture: AppFixture) -> Video? {
    if case let .player(model, _) = fixture.model.screen { model.video } else { nil }
  }

  func testEachLinkFormOpensWhatItNames() async throws {
    let videos = [Feed.live("now"), Feed.video("old"), Feed.video("clip", kind: "posted-video")]
    let launches = [Feed.launch("launch-1")]
    var fixture = try await linked("adastratv://video/clip", [Feed.video("old"), Feed.video("clip")])
    XCTAssertEqual(playing(fixture)?.id, "clip")
    XCTAssertNil(fixture.model.openingStill)
    fixture = try await linked("adastratv://play/old", videos)
    XCTAssertEqual(playing(fixture)?.id, "old", "a finished video plays as a recording")
    XCTAssertNil(fixture.model.openingStill)
    fixture = try await linked("adastratv://play/now", videos)
    XCTAssertEqual(playing(fixture)?.id, "now")
    fixture = try await linked("adastratv://countdown/launch-1", videos, launches: launches)
    guard case let .countdown(id) = fixture.model.screen else { return XCTFail(fixture.model.screen.name) }
    XCTAssertEqual(id, "launch-1")
    fixture = try await linked("adastratv://open", videos)
    XCTAssertEqual(playing(fixture)?.id, "now")
  }

  func testPlayWithSeveralLiveOpensThatOneUntilTheSplitExists() async throws {
    let fixture = try await linked(
      "adastratv://play/older", [Feed.live("newer", minutesAgo: 1), Feed.live("older", minutesAgo: 30)]
    )
    XCTAssertEqual(playing(fixture)?.id, "older")
  }

  func testAnUnknownOrUnplayableIdOrAWebAddressBehavesLikeOpen() async throws {
    let nothing = [Feed.video("old"), Feed.video("gone", stream: false), Feed.video("later", state: "upcoming")]
    for link in [
      "adastratv://play/missing", "adastratv://video/missing", "adastratv://countdown/missing",
      "adastratv://play/gone", "adastratv://video/later", "adastratv://play/https://evil.example/a.m3u8",
      "adastratv://video/https%3A%2F%2Fevil.example%2Fa.m3u8", "adastratv://play/../../x",
    ] {
      let fixture = try await linked(link, nothing)
      XCTAssertEqual(fixture.model.screen.name, "gallery", link)
      XCTAssertTrue(fixture.bin.players.isEmpty, link)
    }
    let fixture = try await linked("adastratv://play/missing", [Feed.live("now")])
    XCTAssertEqual(playing(fixture)?.id, "now", "an unknown id did what opening does")
  }

  func testALinkBeforeTheFirstAnswerWaitsForIt() async throws {
    let fixture = try AppFixture(test: self)
    try await fixture.startHanging(sleepers: 2)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://video/old")))
    await fixture.advance(by: 2)
    fixture.answer(Feed.data([Feed.live("now"), Feed.video("old")]))
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    XCTAssertEqual(playing(fixture)?.id, "old")
    XCTAssertEqual(fixture.model.history, ["opening", "player"])
  }

  func testAnIdMissingFromTheSavedCopyWaitsForTheFreshOne() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://video/new")))
    await fixture.advance(by: 3)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "opening", "an id the saved copy lacks was treated as unknown")
    await fixture.advance(by: 2)
    fixture.answer(Feed.data([Feed.video("old"), Feed.video("new")]))
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    XCTAssertEqual(playing(fixture)?.id, "new")
  }

  func testAnIdTheSavedCopyLacksIsUnknownOnceTheWindowEndsWithNoFreshCopy() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://video/new")))
    await fixture.advance(by: 3)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "opening")
    await fixture.advance(by: 7)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the link kept the opening waiting past the window")
  }

  func testALinkThatArrivesWithoutAConnectionIsDroppedNotKeptForLater() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.reachability.set(isOnline: false)
    var ok = await waitUntil { if case .noConnection = fixture.catalog.state { true } else { false } }
    XCTAssertTrue(ok)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://video/old")))
    fixture.reachability.set(isOnline: true)
    fixture.serve(Feed.data([Feed.live("now"), Feed.video("old")]))
    ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "gallery", "a link held offline took effect on reconnect")
  }

  func testLinkParsing() throws {
    let cases: [(String, DeepLink?)] = [
      ("adastratv://open", .open), ("ADASTRATV://OPEN", .open), ("adastratv://play/abc-1", .play("abc-1")),
      ("adastratv://video/x_y-z", .video("x_y-z")), ("adastratv://countdown/launch-2", .countdown("launch-2")),
      ("adastratv://play", .open), ("adastratv://play/", .open), ("adastratv://play/a/b", .open),
      ("adastratv://play/a%20b", .open), ("adastratv://elsewhere/abc", .open), ("adastratv://user@play/abc", .open),
      ("adastratv://play/https://evil.example/x.m3u8", .open),
      ("adastratv://play/https%3A%2F%2Fevil.example", .open),
      ("adastratv://play/abc?stream=https://evil.example/x", .play("abc")),
      ("adastratv://play/\(String(repeating: "a", count: 64))", .play(String(repeating: "a", count: 64))),
      ("adastratv://play/\(String(repeating: "a", count: 65))", .open), ("adastratv://play/a.b", .open),
      ("https://example.com/play/abc", nil), ("other://open", nil),
    ]
    for (text, expected) in cases {
      XCTAssertEqual(try DeepLink(url: XCTUnwrap(URL(string: text))), expected, text)
    }
  }
}
