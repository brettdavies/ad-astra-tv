@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class CatalogStoreRefreshTests: XCTestCase {
  private typealias Build = ManifestBuilder

  func testOfflineWithASavedCopyCarriesItAndOfflineWithNoneCarriesNothing() async throws {
    let withSaved = try StoreHarness(online: false, test: self)
    try withSaved.save(Build.listing(["saved"]))
    withSaved.store.start()
    var ok = try await withSaved.waitForState(.noConnection(withSaved.catalog(Build.listing(["saved"]))))
    XCTAssertTrue(ok)
    let bare = try StoreHarness(online: false, test: self)
    bare.store.start()
    ok = await bare.waitForState(.noConnection(nil))
    XCTAssertTrue(ok)
    XCTAssertTrue(bare.fetcher.requests.isEmpty)
  }

  func testComingOnlineFetchesAndGoingOfflineKeepsTheCopy() async throws {
    let harness = try StoreHarness(online: false, test: self)
    harness.serve(Build.listing(["a"]))
    harness.store.start()
    harness.reachability.set(isOnline: true)
    let fresh = try harness.catalog(Build.listing(["a"]))
    var ok = await harness.waitForState(.ready(fresh, .fresh))
    XCTAssertTrue(ok)
    harness.reachability.set(isOnline: false)
    ok = await harness.waitForState(.noConnection(fresh))
    XCTAssertTrue(ok)
    ok = await harness.waitForSleepers(0)
    XCTAssertTrue(ok)
  }

  func testAFailedRefreshMarksTheCopySavedAndTheNextGoodOneMakesItFreshAgain() async throws {
    let harness = try StoreHarness(test: self)
    harness.serve(Build.listing(["a"]))
    harness.store.start()
    let copy = try harness.catalog(Build.listing(["a"]))
    var ok = await harness.waitForState(.ready(copy, .fresh))
    XCTAssertTrue(ok)
    harness.fetcher.reply(.failure(URLError(.timedOut)))
    ok = await harness.waitForSleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 60)
    ok = await harness.waitForState(.ready(copy, .saved))
    XCTAssertTrue(ok)
    harness.serve(Build.listing(["a"]))
    ok = await harness.waitForSleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 60)
    ok = await harness.waitForState(.ready(copy, .fresh))
    XCTAssertTrue(ok)
  }

  func testRefreshSecondsAreHeldBetweenTenAndNineHundred() async throws {
    for (asked, waits) in [(2, 10.0), (5000, 900.0), (45, 45.0)] {
      let harness = try StoreHarness(test: self)
      let first = Build.listing(["a"], refresh: asked)
      harness.serve(first)
      harness.store.start()
      var ok = try await harness.waitForState(.ready(harness.catalog(first), .fresh))
      XCTAssertTrue(ok)
      ok = await harness.waitForSleepers(1)
      XCTAssertTrue(ok)
      await harness.time.advance(by: waits - 0.1)
      XCTAssertEqual(harness.fetcher.requests.count, 1, "refreshSeconds \(asked)")
      await harness.time.advance(by: 0.1)
      ok = await harness.waitForRequests(2)
      XCTAssertTrue(ok, "refreshSeconds \(asked)")
    }
  }

  func testRefreshAsksAtOnceWhenOnline() async throws {
    let harness = try StoreHarness(test: self)
    harness.serve(Build.listing(["a"]))
    harness.store.start()
    var ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    await harness.store.refresh()
    ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    harness.reachability.set(isOnline: false)
    ok = await harness.waitForSleepers(0)
    XCTAssertTrue(ok)
    await harness.store.refresh()
    XCTAssertEqual(harness.fetcher.requests.count, 2)
  }

  func testRefreshReturnsOnceTheRequestHasSucceeded() async throws {
    let harness = try await startedWithOneCopy()
    let next = Build.listing(["a", "b"])
    harness.fetcher.reply(.hang)
    let refreshing = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertFalse(refreshing.returned.value, "returned before the request ended")
    harness.fetcher.answer(.file(next))
    ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.store.state, try .ready(harness.catalog(next), .fresh))
  }

  func testRefreshReturnsOnceTheRequestHasFailed() async throws {
    let harness = try await startedWithOneCopy()
    let copy = try harness.catalog(Build.listing(["a"]))
    harness.fetcher.reply(.hang)
    let refreshing = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    XCTAssertFalse(refreshing.returned.value)
    harness.fetcher.answer(.failure(URLError(.timedOut)))
    ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.store.state, .ready(copy, .saved))
  }

  func testRefreshReturnsWhenTheRequestTimesOut() async throws {
    let harness = try await startedWithOneCopy()
    let copy = try harness.catalog(Build.listing(["a"]))
    harness.fetcher.reply(.hang)
    let refreshing = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    await settle()
    await harness.time.advance(by: 9.9)
    XCTAssertFalse(refreshing.returned.value, "returned before the limit")
    await harness.time.advance(by: 0.1)
    ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.store.state, .ready(copy, .saved))
  }

  func testRefreshReturnsAtOnceWhenOfflineOrNotStarted() async throws {
    let offline = try StoreHarness(online: false, test: self)
    offline.store.start()
    let offlineRefresh = refresh(offline)
    var ok = await waitUntil { offlineRefresh.returned.value }
    XCTAssertTrue(ok)
    let idle = try StoreHarness(test: self)
    let idleRefresh = refresh(idle)
    ok = await waitUntil { idleRefresh.returned.value }
    XCTAssertTrue(ok)
    XCTAssertTrue(offline.fetcher.requests.isEmpty)
    XCTAssertTrue(idle.fetcher.requests.isEmpty)
  }

  func testCancellingTheCallerReturnsEarlyAndLeavesTheRequestRunning() async throws {
    let harness = try await startedWithOneCopy()
    let next = Build.listing(["a", "b"])
    harness.fetcher.reply(.hang)
    let refreshing = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    refreshing.task.cancel()
    ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok, "a cancelled caller kept waiting")
    harness.fetcher.answer(.file(next))
    ok = try await harness.waitForState(.ready(harness.catalog(next), .fresh))
    XCTAssertTrue(ok, "cancelling the caller stopped the request")
  }

  func testRefreshReturnsWhenTheNetworkGoesAwayDuringTheRequest() async throws {
    let harness = try await startedWithOneCopy()
    let copy = try harness.catalog(Build.listing(["a"]))
    harness.fetcher.reply(.hang)
    let refreshing = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    harness.reachability.set(isOnline: false)
    ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok, "waited on a request that was abandoned")
    XCTAssertEqual(harness.store.state, .noConnection(copy))
  }

  func testStoppingTheStoreReturnsAWaitingRefresh() async throws {
    let harness = try await startedWithOneCopy()
    harness.fetcher.reply(.hang)
    let refreshing = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    harness.store.stop()
    ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok)
  }

  func testTwoRefreshesAtOnceBothReturnOnTheAnswer() async throws {
    let harness = try await startedWithOneCopy()
    harness.fetcher.reply(.hang)
    let first = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    let second = refresh(harness)
    ok = await harness.waitForRequests(3)
    XCTAssertTrue(ok)
    harness.fetcher.answer(.file(Build.listing(["a", "b"])))
    ok = await waitUntil { first.returned.value && second.returned.value }
    XCTAssertTrue(ok)
  }

  func testARefreshReplacedBeforeItsRequestStartsReturnsWithTheNewestRequest() async throws {
    let harness = try await startedWithOneCopy()
    harness.fetcher.reply(.hang)
    let replaced = refresh(harness)
    let replacing = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertFalse(replaced.returned.value, "the replaced refresh returned before the newest request ended")
    harness.fetcher.answer(.file(Build.listing(["a", "b"])))
    ok = await waitUntil { replaced.returned.value && replacing.returned.value }
    XCTAssertTrue(ok)
  }

  func startedWithOneCopy() async throws -> StoreHarness {
    let harness = try StoreHarness(test: self)
    harness.serve(Build.listing(["a"]))
    harness.store.start()
    let ok = try await harness.waitForState(.ready(harness.catalog(Build.listing(["a"])), .fresh))
    XCTAssertTrue(ok)
    return harness
  }

  func refresh(_ harness: StoreHarness) -> (task: Task<Void, Never>, returned: Returned) {
    let returned = Returned()
    let task = Task { @MainActor in
      await harness.store.refresh()
      returned.value = true
    }
    addTeardownBlock { task.cancel() }
    return (task, returned)
  }

  @MainActor
  final class Returned {
    var value = false
  }

  func testTheServersDateCorrectsTheClock() async throws {
    let harness = try StoreHarness(test: self)
    harness.serve(Build.listing(["a"]), serverDate: Build.date("2026-12-23T19:59:15Z"))
    harness.store.start()
    let ok = await waitUntil { harness.corrected.offsetSeconds != 0 }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.corrected.now, Build.date("2026-12-23T19:59:15Z"))
  }

  func testWithNoLocationTheBundledSampleReadsThroughTheLiveFetcher() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "store-\(UUID().uuidString)")
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    let store = try CatalogStore(
      location: CatalogLocation(address: ""), isDebug: false, fetcher: URLSessionFetcher(),
      time: CorrectedTime(base: SystemTime()), reachability: StubReachability(), folder: folder
    )
    addTeardownBlock { @MainActor in store.stop() }
    store.start()
    let ok = await waitUntil { store.state != .waiting }
    XCTAssertTrue(ok)
    guard case let .ready(catalog, .fresh) = store.state else { return XCTFail("\(store.state)") }
    XCTAssertEqual(catalog.videos.count, 24)
    XCTAssertEqual(catalog.launches.count, 2)
  }
}
