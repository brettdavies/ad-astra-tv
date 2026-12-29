import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MissionPageTests: XCTestCase {
  private typealias Feed = ManifestFeed

  private func start(_ fixture: AppFixture) async throws -> [String: Video] {
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    let videos = try XCTUnwrap(fixture.catalog.state.catalog?.videos)
    return Dictionary(uniqueKeysWithValues: videos.map { ($0.id, $0) })
  }

  func testAFinishedBroadcastOpensItsPageAndALiveOneAndAClipPlay() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.video("old"), Feed.video("clip", kind: "posted-video")]))
    let videos = try await start(fixture)

    try fixture.model.openPage(of: XCTUnwrap(videos["old"]))
    XCTAssertEqual(fixture.model.missionPlace?.video.id, "old")
    XCTAssertTrue(fixture.bin.players.isEmpty, "the page started a player")

    for video in try [XCTUnwrap(videos["clip"]), Video.live] {
      fixture.model.openPage(of: video)
      XCTAssertEqual(fixture.model.screen.name, "player", video.id)
    }
  }

  func testBackFromThePlayerShowsThePageWithItsFileOnThePressedButtonAndThenTheStill() async throws {
    let rig = try TogetherPageRig(ids: ["a"], test: self)
    try rig.serveFiles()
    let videos = try await start(rig.fixture)
    try rig.model.openPage(of: XCTUnwrap(videos["a"]))
    let read = await waitUntil { rig.services.launches.launchFile("launch-a") != nil }
    XCTAssertTrue(read, "the page did not ask for the launch file")

    for button in [MissionButton.fromStart, .shortVersion] {
      rig.model.press(button)
      guard case let .player(player, _) = rig.model.screen else { return XCTFail(rig.model.screen.name) }
      XCTAssertEqual(player.options.startAt, 0)
      XCTAssertFalse(player.options.showsOffer)
      XCTAssertEqual(player.options.startsShortVersion, button == .shortVersion)
      rig.model.handle(.leavePlayer(alert: nil))

      XCTAssertEqual(rig.model.missionPlace?.focus, button, "Back led to \(rig.model.screen.name)")
      XCTAssertNotNil(rig.services.launches.launchFile("launch-a"), "the page let its file go")
    }

    rig.model.leaveMission()
    guard case let .gallery(focus) = rig.model.screen else { return XCTFail(rig.model.screen.name) }
    XCTAssertEqual(focus, .video("a"))
    XCTAssertNil(rig.services.launches.launchFile("launch-a"), "the file stayed after the page")
  }

  func testAPageOnItsWayOutDoesNotTakeTheNextOnesPlace() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.video("one"), Feed.video("two")]))
    let videos = try await start(fixture)
    try fixture.model.openPage(of: XCTUnwrap(videos["one"]))
    let first = try XCTUnwrap(fixture.model.missionPlace)
    try fixture.model.show(.mission(MissionPlace(video: XCTUnwrap(videos["two"]), from: .gallery)))
    fixture.model.placeOnPage = .mission(first)

    XCTAssertEqual(fixture.model.missionPlace?.video.id, "two")
  }

  func testAVideoThatIsGoneLeadsBackWithAnAlertAndOneMissingFromAnUnfinishedListStays() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.video("old"), Feed.video("other")]))
    let videos = try await start(fixture)
    try fixture.model.openPage(of: XCTUnwrap(videos["old"]))

    let history = "\(Feed.root)/v1/history/next.json"
    try fixture.fetcher.reply(.failure(URLError(.timedOut)), for: XCTUnwrap(URL(string: history)))
    let moved = Feed.data([Feed.video("other")], generatedAt: "2026-12-23T19:59:40Z")
    var list = try XCTUnwrap(JSONSerialization.jsonObject(with: moved) as? [String: Any])
    list["history"] = history
    try fixture.serve(JSONSerialization.data(withJSONObject: list))
    await fixture.refreshCatalog()
    XCTAssertEqual(fixture.catalog.state.catalog?.videos.map(\.id), ["other"])
    XCTAssertEqual(fixture.model.missionPlace?.video.id, "old", "the page closed for a video that may still be there")
    XCTAssertNil(fixture.model.alert)

    fixture.serve(Feed.data([Feed.video("other")], generatedAt: "2026-12-23T19:59:50Z"))
    await fixture.refreshCatalog()
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertEqual(fixture.model.alert?.title, "Video Not Available")
  }

  func testAVideoThatGoesWhileItPlaysLeadsBackPastItsPageWithAnAlert() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.video("old"), Feed.video("other")]))
    let videos = try await start(fixture)
    try fixture.model.openPage(of: XCTUnwrap(videos["old"]))
    fixture.model.press(.first)

    fixture.serve(Feed.data([Feed.video("other")], generatedAt: "2026-12-23T19:59:50Z"))
    await fixture.refreshCatalog()
    XCTAssertEqual(fixture.model.screen.name, "player")
    fixture.model.handle(.leavePlayer(alert: nil))

    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertEqual(fixture.model.alert?.title, "Video Not Available")
  }

  func testAPageThatIsOpenAsksForItsFileWhenTheListGainsTheAddress() async throws {
    let rig = try TogetherPageRig(ids: ["a"], test: self)
    try rig.serveFiles()
    let listed = rig.catalogData()
    rig.fixture.serve(Feed.data([Feed.video("a", minutesAgo: 600, launchID: "launch-a")]))
    let videos = try await start(rig.fixture)
    try rig.model.openPage(of: XCTUnwrap(videos["a"]))
    XCTAssertNil(rig.services.launches.launchFile("launch-a"))

    var list = try XCTUnwrap(JSONSerialization.jsonObject(with: listed) as? [String: Any])
    list["generatedAt"] = "2026-12-23T19:59:50Z"
    try rig.fixture.serve(JSONSerialization.data(withJSONObject: list))
    await rig.fixture.refreshCatalog()

    let read = await waitUntil { rig.services.launches.launchFile("launch-a") != nil }
    XCTAssertTrue(read, "the open page did not ask for the launch file")
  }
}
