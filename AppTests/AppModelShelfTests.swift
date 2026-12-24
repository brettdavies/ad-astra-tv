import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class AppModelShelfTests: XCTestCase {
  typealias Feed = ManifestFeed

  private final class Calls {
    var count = 0
  }

  private func started(
    _ data: Data, saved: Data? = nil, calls: Calls
  ) throws -> AppFixture {
    let fixture = try AppFixture(saved: saved, test: self)
    fixture.model.shelf.reload = { calls.count += 1 }
    fixture.serve(data)
    return fixture
  }

  private func refresh(_ fixture: AppFixture, with data: Data) async {
    fixture.serve(data)
    await fixture.catalog.refresh()
    await settle()
  }

  private func openApp(_ data: Data, calls: Calls) async throws -> AppFixture {
    let fixture = try started(data, calls: calls)
    fixture.model.start()
    let ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    return fixture
  }

  func testTheFirstFreshCatalogTellsTheSystem() async throws {
    let calls = Calls()
    _ = try await openApp(Feed.data([Feed.video("old")]), calls: calls)
    XCTAssertEqual(calls.count, 1, "the shelf can be older than the app")
  }

  func testARefreshThatChangesOnlyTimesTellsNothing() async throws {
    let calls = Calls()
    let fixture = try await openApp(Feed.data([Feed.live("now")], launches: [Feed.launch("next")]), calls: calls)
    await refresh(fixture, with: Feed.data(
      [Feed.live("now")], launches: [Feed.launch("next")], generatedAt: "2026-12-23T19:59:45Z"
    ))
    XCTAssertEqual(calls.count, 1)
  }

  func testAChangeInWhatIsLiveTellsTheSystemOnce() async throws {
    let calls = Calls()
    let fixture = try await openApp(Feed.data([Feed.video("old")]), calls: calls)
    await refresh(fixture, with: Feed.data([Feed.live("now"), Feed.video("old")], generatedAt: "2026-12-23T19:59:40Z"))
    XCTAssertEqual(calls.count, 2)
    await refresh(fixture, with: Feed.data([Feed.live("now"), Feed.video("old")], generatedAt: "2026-12-23T19:59:50Z"))
    XCTAssertEqual(calls.count, 2)
    await refresh(fixture, with: Feed.data([Feed.live("now"), Feed.live("also"), Feed.video("old")], generatedAt: "2026-12-23T19:59:55Z"))
    XCTAssertEqual(calls.count, 3)
    await refresh(fixture, with: Feed.data([Feed.video("old"), Feed.video("now")], generatedAt: "2026-12-23T19:59:58Z"))
    XCTAssertEqual(calls.count, 4, "the broadcasts ending left the shelf as it was")
  }

  func testANewNextLaunchOrANewPlannedTimeTellsTheSystem() async throws {
    let calls = Calls()
    let fixture = try await openApp(Feed.data([Feed.video("old")]), calls: calls)
    await refresh(fixture, with: Feed.data([Feed.video("old")], launches: [Feed.launch("next")], generatedAt: "2026-12-23T19:59:40Z"))
    XCTAssertEqual(calls.count, 2)
    var moved = Feed.launch("next")
    moved["plannedLiftoffAt"] = Feed.now.addingTimeInterval(9000).formatted(.iso8601)
    await refresh(fixture, with: Feed.data([Feed.video("old")], launches: [moved], generatedAt: "2026-12-23T19:59:50Z"))
    XCTAssertEqual(calls.count, 3, "a slip left the shelf with the old time")
    await refresh(fixture, with: Feed.data([Feed.video("old")], launches: [moved], generatedAt: "2026-12-23T19:59:58Z"))
    XCTAssertEqual(calls.count, 3)
  }

  func testASoonerLaunchTheAppDoesNotSwitchToStillTellsTheSystem() async throws {
    let calls = Calls()
    let fixture = try await openApp(Feed.data([Feed.video("old")], launches: [Feed.launch("a")]), calls: calls)
    var sooner = Feed.launch("b")
    sooner["plannedLiftoffAt"] = Feed.now.addingTimeInterval(3600).formatted(.iso8601)
    await refresh(fixture, with: Feed.data(
      [Feed.video("old")], launches: [Feed.launch("a"), sooner], generatedAt: "2026-12-23T19:59:40Z"
    ))
    XCTAssertEqual(fixture.model.nextLaunch.launchID, "a", "the app switched, so the case under test did not arise")
    XCTAssertEqual(calls.count, 2, "the shelf kept the launch the app no longer shows first")
    sooner["plannedLiftoffAt"] = Feed.now.addingTimeInterval(5400).formatted(.iso8601)
    await refresh(fixture, with: Feed.data(
      [Feed.video("old")], launches: [Feed.launch("a"), sooner], generatedAt: "2026-12-23T19:59:50Z"
    ))
    XCTAssertEqual(calls.count, 3, "a slip of the launch the shelf shows was not passed on")
  }

  func testALaunchThatLosesItsTimeOfDayTellsTheSystemEvenWithTheSameInstant() async throws {
    let calls = Calls()
    var launch = Feed.launch("next")
    launch["plannedLiftoffAt"] = Feed.now.addingTimeInterval(3 * 86400).formatted(.iso8601)
    let fixture = try await openApp(Feed.data([Feed.video("old")], launches: [launch]), calls: calls)
    launch["plannedPrecision"] = "day"
    await refresh(fixture, with: Feed.data([Feed.video("old")], launches: [launch], generatedAt: "2026-12-23T19:59:40Z"))
    XCTAssertEqual(calls.count, 2, "the shelf kept a time the schedule no longer promises")
  }

  func testAChangeInTheRecentVideosTellsTheSystemAndSoDoesARemoval() async throws {
    let calls = Calls()
    let fixture = try await openApp(Feed.data([Feed.video("old")]), calls: calls)
    let flown = Feed.video("flown", minutesAgo: 30, launchID: "f1")
    await refresh(fixture, with: Feed.data([Feed.video("old"), flown], generatedAt: "2026-12-23T19:59:40Z"))
    XCTAssertEqual(calls.count, 2, "a new recording left the shelf as it was")
    await refresh(fixture, with: Feed.data([Feed.video("old"), flown], generatedAt: "2026-12-23T19:59:50Z"))
    XCTAssertEqual(calls.count, 2)
    await refresh(fixture, with: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:58Z"))
    XCTAssertEqual(calls.count, 3, "a removed recording stayed on the shelf")
  }

  func testASavedCopyTellsNothingUntilAFreshOneArrives() async throws {
    let calls = Calls()
    let saved = Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z")
    let fixture = try started(Feed.data([Feed.video("old")]), saved: saved, calls: calls)
    try await fixture.startHanging(sleepers: 3)
    await fixture.advance(by: 3)
    await settle()
    XCTAssertEqual(calls.count, 0)
    fixture.answer(Feed.data([Feed.live("now")]))
    let ok = await waitUntil { calls.count == 1 }
    XCTAssertTrue(ok, "the fresh catalog did not tell the system")
  }

  private final class StoredWhenTold {
    var words: [String?] = []
  }

  private func modelSharing(_ shared: UserDefaults, with fixture: AppFixture) throws -> AppModel {
    let services = fixture.model.services
    let own = try XCTUnwrap(UserDefaults(suiteName: "AppModelShelfTests.\(UUID().uuidString)"))
    return AppModel(services: AppServices(
      time: services.time, fetcher: services.fetcher, reachability: services.reachability,
      makePlayer: services.makePlayer, catalog: services.catalog, savedPlaces: services.savedPlaces,
      preferences: Preferences(defaults: own, shared: shared), launches: services.launches
    ))
  }

  func testSwitchingTheStyleStoresItAndThenTellsTheSystemOnce() throws {
    let fixture = try AppFixture(test: self)
    let name = "AppModelShelfTests.shared.\(UUID().uuidString)"
    let shared = try XCTUnwrap(UserDefaults(suiteName: name))
    addTeardownBlock { shared.removePersistentDomain(forName: name) }
    let model = try modelSharing(shared, with: fixture)
    let told = StoredWhenTold()
    model.shelf.reload = { told.words.append(shared.string(forKey: ShelfStyle.key)) }

    model.setShelfStyle(.fullScreen)
    XCTAssertEqual(told.words, ["fullScreen"], "the system was told before the style was stored, or not once")
    model.setShelfStyle(.cards)
    XCTAssertEqual(told.words, ["fullScreen", "cards"])
    XCTAssertEqual(model.services.preferences.shelfStyle, .cards)
  }

  func testARefreshWithNothingNewTellsNothingAfterTheStyleChanged() async throws {
    let calls = Calls()
    let data = Feed.data([Feed.live("now")], launches: [Feed.launch("next")])
    let fixture = try await openApp(data, calls: calls)
    fixture.model.setShelfStyle(.fullScreen)
    XCTAssertEqual(calls.count, 2)
    await refresh(fixture, with: Feed.data(
      [Feed.live("now")], launches: [Feed.launch("next")], generatedAt: "2026-12-23T19:59:45Z"
    ))
    XCTAssertEqual(calls.count, 2, "a refresh with the same shelf told the system again")
  }

  func testTheTickingTimerNeverTellsTheSystem() async throws {
    let calls = Calls()
    let fixture = try await openApp(Feed.data([Feed.video("old")], launches: [Feed.launch("next")]), calls: calls)
    await fixture.advance(by: 30)
    await settle()
    XCTAssertEqual(calls.count, 1)
  }
}
