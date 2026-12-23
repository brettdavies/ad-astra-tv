import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class CountdownLinkTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func launch(_ id: String, after seconds: Double) -> [String: Any] {
    var entry = Feed.launch(id)
    entry["plannedLiftoffAt"] = Feed.now.addingTimeInterval(seconds).formatted(.iso8601)
    return entry
  }

  private func openApp(launches: [[String: Any]]) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.video("old")], launches: launches))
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

  private func shownCountdown(_ fixture: AppFixture) -> String? {
    if case let .countdown(id) = fixture.model.screen { id } else { nil }
  }

  func testALinkToALaterLaunchOpensItAndTheAppKeepsItWhileItIsShown() async throws {
    for later in [5 * 3600.0, 3 * 86400.0] {
      let launches = [launch("a", after: 7200), launch("b", after: later)]
      let fixture = try await openApp(launches: launches)
      XCTAssertEqual(fixture.model.nextLaunch.launchID, "a", "the app did not start on the sooner launch")
      try await follow("adastratv://countdown/b", in: fixture)
      XCTAssertEqual(shownCountdown(fixture), "b", "\(later)")
      XCTAssertEqual(fixture.model.nextLaunch.launchID, "b", "\(later): the countdown would leave at once")
      fixture.serve(Feed.data([Feed.video("old")], launches: launches, generatedAt: "2026-12-23T19:59:40Z"))
      await fixture.catalog.refresh()
      await fixture.advance(by: 3)
      await settle()
      XCTAssertEqual(fixture.model.nextLaunch.launchID, "b", "\(later): a refresh switched the app back")
      XCTAssertEqual(shownCountdown(fixture), "b")
    }
  }

  func testTheAppGoesBackToItsOwnRulesOnceTheLinkedCountdownIsLeft() async throws {
    let fixture = try await openApp(launches: [launch("a", after: 7200), launch("b", after: 3 * 86400)])
    try await follow("adastratv://countdown/b", in: fixture)
    fixture.model.handle(.settings)
    await fixture.advance(by: 2)
    await settle()
    XCTAssertEqual(fixture.model.nextLaunch.launchID, "a", "the linked launch stayed the app's")
    XCTAssertNil(fixture.model.linkedLaunch)
  }

  func testALinkToALaunchTheManifestLacksChangesNothing() async throws {
    let fixture = try await openApp(launches: [launch("a", after: 7200)])
    try await follow("adastratv://countdown/gone", in: fixture)
    XCTAssertNil(shownCountdown(fixture))
    XCTAssertEqual(fixture.model.nextLaunch.launchID, "a")
    XCTAssertNil(fixture.model.linkedLaunch)
  }
}
