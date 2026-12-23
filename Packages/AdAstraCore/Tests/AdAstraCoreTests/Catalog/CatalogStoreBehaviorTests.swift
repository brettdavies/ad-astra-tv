@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class CatalogStoreBehaviorTests: XCTestCase {
  private typealias Build = ManifestBuilder

  private func hangingStart(saved: Data? = nil) async throws -> StoreHarness {
    let harness = try StoreHarness(test: self)
    if let saved { try harness.save(saved) }
    harness.fetcher.reply(.hang)
    harness.store.start()
    let ok = await harness.waitForSleepers(saved == nil ? 1 : 2)
    XCTAssertTrue(ok)
    return harness
  }

  private func assertSavedCopyAppearsAtThreeSeconds(_ harness: StoreHarness, _ saved: Data) async throws {
    await settle()
    await harness.time.advance(by: 2.9)
    XCTAssertEqual(harness.store.state, .waiting)
    await harness.time.advance(by: 0.1)
    let ok = try await harness.waitForState(.ready(harness.catalog(saved), .saved))
    XCTAssertTrue(ok)
  }

  func testARefreshDuringTheFirstRequestDoesNotDelayTheSavedCopy() async throws {
    let saved = Build.listing(["saved"])
    let harness = try await hangingStart(saved: saved)
    let refreshing = Task { await harness.store.refresh() }
    addTeardownBlock { refreshing.cancel() }
    try await assertSavedCopyAppearsAtThreeSeconds(harness, saved)
  }

  func testAnOnlineEventDuringTheFirstRequestDoesNotDelayTheSavedCopy() async throws {
    let saved = Build.listing(["saved"])
    let harness = try await hangingStart(saved: saved)
    harness.reachability.set(isOnline: true)
    try await assertSavedCopyAppearsAtThreeSeconds(harness, saved)
  }

  func testLosingTheNetworkDuringARequestStaysOfflineAndDropsTheRequest() async throws {
    let saved = Build.listing(["saved"])
    let harness = try await hangingStart(saved: saved)
    harness.reachability.set(isOnline: false)
    var ok = try await harness.waitForState(.noConnection(harness.catalog(saved)))
    XCTAssertTrue(ok)
    ok = await waitUntil { harness.time.pendingSleepers == 0 && harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok)
    await harness.time.advance(by: 60)
    XCTAssertEqual(harness.store.state, try .noConnection(harness.catalog(saved)))
  }

  func testAFailedFirstLoadWithNothingSavedTriesAgainAfterThirtySeconds() async throws {
    let harness = try StoreHarness(test: self)
    harness.fetcher.reply(.failure(URLError(.cannotConnectToHost)))
    harness.store.start()
    var ok = await harness.waitForState(.unavailable)
    XCTAssertTrue(ok)
    ok = await harness.waitForSleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 29.9)
    await settle()
    XCTAssertEqual(harness.fetcher.requests.count, 1)
    await harness.time.advance(by: 0.1)
    ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
  }

  func testRefreshWhileOfflineAsksNothingUntilTheNetworkReturns() async throws {
    let harness = try StoreHarness(online: false, test: self)
    harness.serve(Build.listing(["a"]))
    harness.store.start()
    await harness.store.refresh()
    await settle()
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
    harness.reachability.set(isOnline: true)
    let ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
  }

  func testAskingToStartTwiceStartsOnce() async throws {
    let harness = try await hangingStart()
    var ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    harness.store.start()
    await settle()
    XCTAssertEqual(harness.fetcher.requests.count, 1)
    ok = harness.fetcher.pendingRequests == 1 && harness.time.pendingSleepers == 1
    XCTAssertTrue(ok)
  }

  func testStoppingDuringARequestDropsTheRequestAndEveryTimer() async throws {
    let harness = try await hangingStart()
    harness.store.stop()
    let ok = await waitUntil { harness.time.pendingSleepers == 0 && harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok)
    await harness.time.advance(by: 120)
    XCTAssertEqual(harness.store.state, .waiting)
    XCTAssertEqual(harness.fetcher.requests.count, 1)
  }
}
