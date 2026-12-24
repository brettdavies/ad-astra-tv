import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherLinkTests: XCTestCase {
  private let ids = ["a", "b", "c"]
  private let link = URL(string: "adastratv://together/a/b")!

  private func address(_ id: String) -> URL {
    URL(string: "\(ManifestFeed.root)/v1/launches/launch-\(id).json")!
  }

  private func past(_ id: String, minutesAgo: Double, launch: String? = nil) -> [String: Any] {
    ManifestFeed.video(id, state: "ended", minutesAgo: minutesAgo, launchID: launch ?? "launch-\(id)")
  }

  private func library(live: Bool = false) -> Data {
    var videos = [past("a", minutesAgo: 600), past("b", minutesAgo: 700), past("c", minutesAgo: 800)]
    videos.append(past("twin", minutesAgo: 900, launch: "launch-a"))
    videos.append(ManifestFeed.video("nofile", state: "ended", minutesAgo: 950, launchID: "launch-none"))
    if live { videos.append(ManifestFeed.live("now")) }
    let entries = ids.map {
      ["id": "launch-\($0)", "title": "Launch \($0)", "url": address($0).absoluteString, "liftoffSignedOff": true]
    }
    return ManifestFeed.data(videos, launches: entries)
  }

  private func launchFile(_ id: String) throws -> Data {
    let stamp = ManifestFeed.now.formatted(.iso8601)
    return try JSONSerialization.data(withJSONObject: [
      "schemaVersion": 1, "id": "launch-\(id)", "generatedAt": stamp, "refreshSeconds": 3600,
      "status": "lifted-off", "liftoffAt": ManifestFeed.now.addingTimeInterval(-3600).formatted(.iso8601),
      "clockCheckedAt": stamp, "events": [], "liftoffAtSignedOff": true,
    ] as [String: Any])
  }

  private func serveFiles(_ fixture: AppFixture, working: Bool = true) throws {
    for id in ids {
      let reply: StubFetcher.Reply = working ? try .file(launchFile(id)) : .failure(URLError(.timedOut))
      fixture.fetcher.reply(reply, for: address(id))
    }
  }

  private func fixture(live: Bool = false, cold: Bool = false, files: Bool = true) throws -> AppFixture {
    let data = library(live: live)
    let fixture = try AppFixture(saved: cold ? data : nil, test: self)
    fixture.serve(data)
    try serveFiles(fixture, working: files)
    return fixture
  }

  private func opened(_ fixture: AppFixture, cold: Bool = false) async throws -> MultiviewModel {
    if cold {
      fixture.model.handle(url: link)
      fixture.model.start()
    } else {
      fixture.model.start()
      let started = await waitUntil { fixture.model.screen.name != "opening" }
      XCTAssertTrue(started, "the app did not open")
      fixture.model.handle(url: link)
    }
    let up = await waitUntil { fixture.model.multiview?.tiles.count == 2 }
    XCTAssertTrue(up, "the two pictures did not open")
    return try XCTUnwrap(fixture.model.multiview)
  }

  private func date(_ multiview: MultiviewModel) {
    for tile in multiview.tiles { (tile.player as? FakePlayer)?.dateOrigin = ManifestFeed.now.addingTimeInterval(-4000) }
  }

  private func step(_ fixture: AppFixture, _ seconds: Double) async {
    await settle()
    await fixture.advance(by: seconds)
    await settle()
  }

  func testTheLinkOpensTheTwoVideosAndTurnsOnByItself() async throws {
    let fixture = try fixture()
    let multiview = try await opened(fixture)
    XCTAssertEqual(multiview.tiles.map(\.id), ["a", "b"])
    XCTAssertEqual(multiview.soundID, "a")
    let offered = await waitUntil { multiview.together.controls == .offered }
    XCTAssertTrue(offered, "the launch files did not load")
    await step(fixture, 1)
    XCTAssertFalse(multiview.together.isOn, "it came on before the players knew their dates")
    date(multiview)
    await step(fixture, 0.25)
    XCTAssertTrue(multiview.together.isOn)
  }

  func testAColdStartFromTheSavedListOpensTheSameWhileSomethingIsLiveWithNoLivePictureAdded() async throws {
    let fixture = try fixture(live: true, cold: true)
    let multiview = try await opened(fixture, cold: true)
    XCTAssertEqual(Set(multiview.tiles.map(\.id)), ["a", "b"])
    let offered = await waitUntil { multiview.together.controls == .offered }
    XCTAssertTrue(offered, "the launch files did not load")
    XCTAssertEqual(multiview.moreLine, nil, "a live video is waiting")
    date(multiview)
    await step(fixture, 0.25)
    XCTAssertTrue(multiview.together.isOn)
    XCTAssertEqual(Set(multiview.tiles.map(\.id)), ["a", "b"], "a live picture was added")
  }

  func testItWaitsForLaunchFilesThatComeLate() async throws {
    let fixture = try fixture(files: false)
    let multiview = try await opened(fixture)
    date(multiview)
    await step(fixture, 2)
    XCTAssertFalse(multiview.together.isOn)
    try serveFiles(fixture)
    for _ in 0 ..< 40 where !multiview.together.isOn { await step(fixture, 0.25) }
    XCTAssertTrue(multiview.together.isOn, "it did not turn on once the launch files arrived")
  }

  func testItWaitsForAPlayerWithoutADate() async throws {
    let fixture = try fixture()
    let multiview = try await opened(fixture)
    let offered = await waitUntil { multiview.together.controls == .offered }
    XCTAssertTrue(offered)
    (multiview.tiles[0].player as? FakePlayer)?.dateOrigin = ManifestFeed.now.addingTimeInterval(-4000)
    await step(fixture, 3)
    XCTAssertFalse(multiview.together.isOn, "it came on with one player that had no date")
    date(multiview)
    await step(fixture, 0.25)
    XCTAssertTrue(multiview.together.isOn)
  }

  func testItDoesNotTurnOnAfterAPictureIsReplaced() async throws {
    let fixture = try fixture()
    let multiview = try await opened(fixture)
    let offered = await waitUntil { multiview.together.controls == .offered }
    XCTAssertTrue(offered)
    multiview.perform(.remove)
    let third = try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == "c" })
    multiview.add(third)
    await settle()
    XCTAssertEqual(Set(multiview.tiles.map(\.id)), ["b", "c"])
    let again = await waitUntil { multiview.together.controls == .offered }
    XCTAssertTrue(again, "the new pair is not one that can start together")
    date(multiview)
    await step(fixture, 3)
    XCTAssertFalse(multiview.together.isOn)
  }

  func testItStopsWaitingWhenTheViewerPausesAndLeavesThePicturesAsTheyAre() async throws {
    let fixture = try fixture()
    let multiview = try await opened(fixture)
    let offered = await waitUntil { multiview.together.controls == .offered }
    XCTAssertTrue(offered)
    multiview.togglePlayPause()
    let paused = try XCTUnwrap(multiview.tile("a")?.player as? FakePlayer)
    XCTAssertFalse(paused.wantsToPlay, "the pause did not reach the player")
    date(multiview)
    await step(fixture, 3)
    XCTAssertFalse(multiview.together.isOn)
    XCTAssertFalse(paused.wantsToPlay, "it started the video the viewer paused")
  }

  func testItDoesNotTurnOnWhileAPictureIsFullScreen() async throws {
    let fixture = try fixture()
    let multiview = try await opened(fixture)
    let offered = await waitUntil { multiview.together.controls == .offered }
    XCTAssertTrue(offered)
    fixture.model.openTile("a")
    XCTAssertTrue(multiview.isFullScreen)
    date(multiview)
    await step(fixture, 3)
    XCTAssertFalse(multiview.together.isOn)
  }

  func testItGivesUpAfterThirtySeconds() async throws {
    let fixture = try fixture()
    let multiview = try await opened(fixture)
    let offered = await waitUntil { multiview.together.controls == .offered }
    XCTAssertTrue(offered)
    for _ in 0 ..< 124 { await step(fixture, 0.25) }
    date(multiview)
    await step(fixture, 5)
    XCTAssertFalse(multiview.together.isOn, "it was still waiting after 30 seconds")
    XCTAssertEqual(multiview.together.controls, .offered, "the button in the controls still works")
  }

  func testALinkThatNamesNothingTheAppCanPairActsLikeOpen() async throws {
    let fixture = try fixture(live: true)
    fixture.model.start()
    let started = await waitUntil { fixture.model.screen.name != "opening" }
    XCTAssertTrue(started)
    let catalog = try XCTUnwrap(fixture.catalog.state.catalog)
    let now = ManifestFeed.now
    let model = fixture.model
    XCTAssertNotNil(model.landing(for: .together("a", "b"), in: catalog, now: now))
    XCTAssertNil(model.landing(for: .together("a", "missing"), in: catalog, now: now), "one ID missing")
    XCTAssertNil(model.landing(for: .together("a", "a"), in: catalog, now: now), "twice the same")
    XCTAssertNil(model.landing(for: .together("a", "now"), in: catalog, now: now), "a live video")
    XCTAssertNil(model.landing(for: .together("a", "nofile"), in: catalog, now: now), "a launch the list lacks")
    XCTAssertNil(model.landing(for: .together("a", "twin"), in: catalog, now: now), "one launch twice")
    let before = model.screen.name
    try model.handle(url: XCTUnwrap(URL(string: "adastratv://together/a/missing")))
    XCTAssertEqual(model.screen.name, before)
    XCTAssertNil(model.multiview)
  }

  func testTheLinkNeedsExactlyTwoVideoIdentifiers() {
    func read(_ text: String) -> DeepLink? { URL(string: "adastratv://\(text)").flatMap { DeepLink(url: $0) } }
    XCTAssertEqual(read("together/a/b"), .together("a", "b"))
    XCTAssertEqual(read("together/a"), .open)
    XCTAssertEqual(read("together/a/b/c"), .open)
    XCTAssertEqual(read("together"), .open)
    XCTAssertEqual(read("together/a/b%20c"), .open)
    XCTAssertEqual(read("together/a/.."), .open)
  }
}
