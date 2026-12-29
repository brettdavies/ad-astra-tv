import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TroubleTests: XCTestCase {
  typealias Feed = ManifestFeed

  private let liveAndOld = Feed.data([Feed.live("now"), Feed.video("old")])

  private func offlineOnTheMessage() async throws -> AppFixture {
    let fixture = try AppFixture(online: false, test: self)
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "trouble" }
    XCTAssertTrue(ok, "the message did not show")
    return fixture
  }

  private func comeBackOnline(_ fixture: AppFixture) async {
    fixture.serve(liveAndOld)
    fixture.reachability.set(isOnline: true)
    _ = await waitUntil { fixture.catalogIsFresh }
    await settle()
  }

  func testTheConnectionReturningWithinTenSecondsWithNothingPressedStartsTheLiveVideo() async throws {
    let fixture = try await offlineOnTheMessage()
    await fixture.advance(by: 4)
    await comeBackOnline(fixture)
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok, "the live video did not start")
    XCTAssertEqual(fixture.model.openingStill?.id, "now")
  }

  func testNothingLiveIsOfferedWithoutAConnection() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(liveAndOld)
    fixture.model.start()
    _ = await waitUntil { fixture.catalogIsFresh }
    let services = fixture.model.services
    XCTAssertEqual(services.offeredLive(at: services.time.now).videos.map(\.id), ["now"])
    fixture.reachability.set(isOnline: false)
    _ = await waitUntil { !fixture.catalogIsFresh }
    XCTAssertEqual(services.offeredLive(at: services.time.now).videos.map(\.id), [])
  }

  func testTryAgainStaysBusyForASecondEvenOffline() async throws {
    let fixture = try await offlineOnTheMessage()
    var finished = false
    let press = Task {
      await fixture.model.services.perform(.tryAgain)
      finished = true
    }
    await settle()
    await fixture.advance(by: 0.9)
    XCTAssertFalse(finished, "it was done before a second had passed")
    await fixture.advance(by: 0.1)
    await press.value
    XCTAssertTrue(finished)
  }

  func testOnlyOneTryAgainCountsWhileItIsBusy() async throws {
    let fixture = try AppFixture(test: self)
    try await fixture.startHanging(sleepers: 2)
    let before = catalogRequests(fixture)
    for _ in 0 ..< 2 {
      Task { await fixture.model.services.perform(.tryAgain) }
      await settle()
    }
    XCTAssertEqual(catalogRequests(fixture), before + 1, "the second press asked again")
  }

  func testTheSameReturnAfterAPressShowsTheListAndStartsNothing() async throws {
    let fixture = try await offlineOnTheMessage()
    await fixture.advance(by: 4)
    fixture.model.pressed()
    await comeBackOnline(fixture)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the list did not show")
    XCTAssertTrue(fixture.bin.players.isEmpty, "a video started after a press")
  }

  func testTheConnectionReturningAfterTenSecondsShowsTheListAndStartsNothing() async throws {
    let fixture = try await offlineOnTheMessage()
    await fixture.advance(by: 10)
    await comeBackOnline(fixture)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the list did not show")
    XCTAssertTrue(fixture.bin.players.isEmpty, "a video started after the first ten seconds")
    XCTAssertEqual(fixture.model.history, ["opening", "trouble", "gallery"])
  }

  func testServerTroubleAnsweredAtOnceThenAFreshAnswerWithinTenSecondsStartsTheLiveVideo() async throws {
    let fixture = try AppFixture(test: self)
    fixture.model.start()
    var ok = await waitUntil { fixture.model.screen.name == "trouble" }
    XCTAssertTrue(ok)
    await fixture.advance(by: 5)
    fixture.serve(liveAndOld)
    await fixture.catalog.refresh()
    ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok, "the live video did not start")
  }

  func testAMessageAtTenSecondsFollowedByALaterAnswerShowsTheListNotTheVideo() async throws {
    let fixture = try AppFixture(test: self)
    try await fixture.startHanging(sleepers: 2)
    await fixture.advance(by: 10)
    var ok = await waitUntil { fixture.model.screen.name == "trouble" }
    XCTAssertTrue(ok)
    fixture.serve(liveAndOld)
    await fixture.advance(by: CatalogStore.retrySeconds)
    ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the list did not show")
    XCTAssertTrue(fixture.bin.players.isEmpty, "a video started long after the opening")
  }

  func testReturningToTheAppFromTheMessageWithNothingLiveShowsTheList() async throws {
    let fixture = try await offlineOnTheMessage()
    fixture.model.scenePhaseChanged(.background)
    fixture.serve(Feed.data([Feed.video("old")]))
    fixture.reachability.set(isOnline: true)
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the message stayed after coming back")
  }

  func testALinkOpenedWhileReturningFromTheMessageIsCarriedOut() async throws {
    let fixture = try await offlineOnTheMessage()
    fixture.model.scenePhaseChanged(.background)
    fixture.serve(liveAndOld)
    fixture.reachability.set(isOnline: true)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/old")))
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil {
      if case let .player(player, _) = fixture.model.screen { player.video.id == "old" } else { false }
    }
    XCTAssertTrue(ok, "the link was not carried out")
  }

  func testALinkIsCarriedOutWhenTheConnectionReturnsAgainWhileTheReturnWaitsForTheList() async throws {
    let fixture = try await offlineOnTheMessage()
    fixture.model.scenePhaseChanged(.background)
    fixture.fetcher.reply(.hang)
    fixture.reachability.set(isOnline: true)
    var ok = await waitUntil { self.catalogRequests(fixture) == 1 }
    XCTAssertTrue(ok, "the returning connection did not ask")
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/old")))
    fixture.model.scenePhaseChanged(.active)
    ok = await waitUntil { self.catalogRequests(fixture) == 2 }
    XCTAssertTrue(ok, "the return to the app did not ask")
    fixture.reachability.set(isOnline: true)
    ok = await waitUntil { self.catalogRequests(fixture) == 3 }
    XCTAssertTrue(ok, "the second return of the connection did not ask")
    await settle()
    fixture.answer(liveAndOld)
    ok = await waitUntil {
      if case let .player(player, _) = fixture.model.screen { player.video.id == "old" } else { false }
    }
    XCTAssertTrue(ok, "the link was not carried out")
  }

  private func catalogRequests(_ fixture: AppFixture) -> Int {
    fixture.fetcher.requests.filter { $0.lastPathComponent == "catalog.json" }.count
  }

  func testALinkWaitingWhenServerTroubleShowsIsCarriedOutOnAFreshAnswerWithinTenSeconds() async throws {
    let fixture = try AppFixture(test: self)
    fixture.model.start()
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/old")))
    var ok = await waitUntil { fixture.model.screen.name == "trouble" }
    XCTAssertTrue(ok)
    await fixture.advance(by: 5)
    fixture.serve(liveAndOld)
    await fixture.catalog.refresh()
    ok = await waitUntil {
      if case let .player(player, _) = fixture.model.screen { player.video.id == "old" } else { false }
    }
    XCTAssertTrue(ok, "the link was not carried out")
  }

  func testALinkStillWaitingWhenTheMessageShowsAtTenSecondsIsDropped() async throws {
    let fixture = try AppFixture(test: self)
    try await fixture.startHanging(sleepers: 2)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/old")))
    await fixture.advance(by: 10)
    var ok = await waitUntil { fixture.model.screen.name == "trouble" }
    XCTAssertTrue(ok)
    fixture.serve(liveAndOld)
    await fixture.advance(by: CatalogStore.retrySeconds)
    ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the list did not show")
    XCTAssertTrue(fixture.bin.players.isEmpty, "a link held for a minute took effect")
  }

  func testLeavingAVideoOpenedFromAllVideosReturnsToThatVideosStill() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.allVideos)
    guard case let .allVideos(first) = fixture.model.screen else { return XCTFail("not in Browse Videos") }
    XCTAssertNil(first)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.handle(.leavePlayer(alert: nil))
    guard case let .allVideos(focus) = fixture.model.screen else { return XCTFail("not back in Browse Videos") }
    XCTAssertEqual(focus, Video.recorded.id)
  }
}
