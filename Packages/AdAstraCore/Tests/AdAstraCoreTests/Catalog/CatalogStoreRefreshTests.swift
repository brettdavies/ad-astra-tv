@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class CatalogStoreRefreshTests: XCTestCase {
  private typealias Build = ManifestBuilder

  func testOfflineWithASavedCopyCarriesItAndOfflineWithNoneCarriesNothing() throws {
    let withSaved = try StoreHarness(online: false, test: self)
    try withSaved.save(Build.listing(["saved"]))
    withSaved.store.start()
    XCTAssertEqual(withSaved.store.state, try .noConnection(withSaved.catalog(Build.listing(["saved"]))))
    let bare = try StoreHarness(online: false, test: self)
    bare.store.start()
    XCTAssertEqual(bare.store.state, .noConnection(nil))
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
    harness.store.refresh()
    ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    harness.reachability.set(isOnline: false)
    ok = await harness.waitForSleepers(0)
    XCTAssertTrue(ok)
    harness.store.refresh()
    await settle()
    XCTAssertEqual(harness.fetcher.requests.count, 2)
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
