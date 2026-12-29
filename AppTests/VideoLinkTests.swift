import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class VideoLinkTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func openApp(_ videos: [[String: Any]]) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data(videos))
    fixture.model.start()
    let ok = await waitUntil { fixture.catalogIsFresh && fixture.model.screen.name != "opening" }
    XCTAssertTrue(ok)
    fixture.model.handle(.settings)
    return fixture
  }

  private func follow(_ link: String, in fixture: AppFixture) async throws {
    try fixture.model.handle(url: XCTUnwrap(URL(string: link)))
    await settle()
  }

  private func galleryFocus(_ fixture: AppFixture) -> GalleryFocus? {
    if case let .gallery(focus) = fixture.model.screen { focus } else { nil }
  }

  private func showsPage(of id: String, in fixture: AppFixture) -> Bool { fixture.model.missionPlace?.video.id == id }

  func testAVideoLinkOpensAFinishedBroadcastsPageAndPlaysALiveOne() async throws {
    let fixture = try await openApp([Feed.live("now"), Feed.video("old")])
    try await follow("adastratv://video/old", in: fixture)
    XCTAssertTrue(showsPage(of: "old", in: fixture), "it opened \(fixture.model.screen.name)")
    fixture.model.leaveMission()
    XCTAssertEqual(galleryFocus(fixture), .video("old"))

    fixture.model.handle(.settings)
    try await follow("adastratv://video/now", in: fixture)
    XCTAssertEqual(fixture.model.screen.name, "player")
  }

  func testAnUnknownRemovedOrUnplayableVideoOpensNothing() async throws {
    for id in ["missing", "gone", "later", "other-kind"] {
      let fixture = try await openApp(
        [
          Feed.live("now"), Feed.video("gone", stream: false), Feed.video("later", state: "upcoming"),
          Feed.video("other-kind", kind: "posted-video"),
        ]
      )
      let opened = fixture.bin.players.count
      try await follow("adastratv://video/\(id)", in: fixture)
      XCTAssertEqual(fixture.model.screen.name, "settings", id)
      XCTAssertEqual(fixture.bin.players.count, opened, id)
    }
  }

  func testAskingForTheScreenAlreadyShownBuildsItAgain() async throws {
    let fixture = try await openApp([Feed.video("old"), Feed.video("older", minutesAgo: 90)])
    try await follow("adastratv://video/old", in: fixture)
    let first = fixture.model.path
    try await follow("adastratv://video/old", in: fixture)
    XCTAssertNotEqual(fixture.model.path, first, "the same link left the shown screen as it was")
    XCTAssertTrue(showsPage(of: "old", in: fixture))
  }

  func testAVideoLinkLandedFromASavedCopyIsNotFollowedByTheOpeningRules() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    try await follow("adastratv://video/old", in: fixture)
    await fixture.advance(by: 3)
    var ok = await waitUntil { self.showsPage(of: "old", in: fixture) }
    XCTAssertTrue(ok, "the link did not land on the saved copy")
    fixture.answer(Feed.data([Feed.live("now"), Feed.video("old")]))
    ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertTrue(showsPage(of: "old", in: fixture), "the fresh copy moved the viewer on to live")
    XCTAssertTrue(fixture.bin.players.isEmpty)
  }
}
