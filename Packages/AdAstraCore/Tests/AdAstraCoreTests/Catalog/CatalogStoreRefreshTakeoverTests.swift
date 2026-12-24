@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

extension CatalogStoreRefreshTests {
  private typealias Build = ManifestBuilder

  func testARefreshWaitsForTheRequestOfTheConnectionReturningDuringIt() async throws {
    let harness = try await startedWithOneCopy()
    let next = Build.listing(["a", "b"])
    let refreshing = try await refreshTakenOverByTheReturningConnection(harness)
    harness.fetcher.answer(.file(next))
    let ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.store.state, try .ready(harness.catalog(next), .fresh))
  }

  func testStoppingTheStoreReturnsARefreshWhoseRequestWasTakenOver() async throws {
    let harness = try await startedWithOneCopy()
    let refreshing = try await refreshTakenOverByTheReturningConnection(harness)
    harness.store.stop()
    let ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok)
  }

  func testTheNetworkGoingAwayReturnsARefreshWhoseRequestWasTakenOver() async throws {
    let harness = try await startedWithOneCopy()
    let refreshing = try await refreshTakenOverByTheReturningConnection(harness)
    harness.reachability.set(isOnline: false)
    let ok = await waitUntil { refreshing.returned.value }
    XCTAssertTrue(ok)
  }

  private func refreshTakenOverByTheReturningConnection(
    _ harness: StoreHarness
  ) async throws -> (task: Task<Void, Never>, returned: Returned) {
    harness.fetcher.reply(.hang)
    let refreshing = refresh(harness)
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    harness.reachability.set(isOnline: true)
    ok = await harness.waitForRequests(3)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertFalse(refreshing.returned.value, "returned before the newest request ended")
    return refreshing
  }
}
