@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class CatalogStoreHistoryEventTests: XCTestCase {
  private typealias Hist = HistoryBuilder

  private func loaded(manifest: [String], history: [String]) async throws -> StoreHarness {
    let harness = try StoreHarness(test: self)
    harness.serveManifest(Hist.manifest(manifest))
    harness.serveHistory(Hist.history(history))
    harness.store.start()
    let ok = await harness.waitForIDs(manifest + history, .fresh)
    XCTAssertTrue(ok)
    let asleep = await harness.waitForSleepers(1)
    XCTAssertTrue(asleep)
    return harness
  }

  func testAHistoryArrivingGivesNoEvent() async throws {
    let harness = try await loaded(manifest: ["a"], history: ["old1", "old2"])
    await settle()
    XCTAssertEqual(harness.events, [])
  }

  func testAnItemMovingFromTheManifestToTheHistoryGivesNoRemovedEvent() async throws {
    let harness = try await loaded(manifest: ["a", "b"], history: ["old"])
    harness.serveManifest(Hist.manifest(["a"], history: "h2"))
    harness.fetcher.reply(.hang, for: Hist.url("h2"))
    var ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForIDs(["a", "old"], .fresh)
    XCTAssertTrue(ok)
    ok = await harness.waitForHang()
    XCTAssertTrue(ok)
    harness.fetcher.answer(.file(Hist.history(["b", "old"])))
    ok = await harness.waitForIDs(["a", "b", "old"], .fresh)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.removedIDs, [])
  }

  func testAnItemInNeitherListGivesRemovedOnceTheNewHistoryHasLoaded() async throws {
    let harness = try await loaded(manifest: ["a", "b"], history: ["old"])
    harness.serveManifest(Hist.manifest(["a"], history: "h2"))
    harness.fetcher.reply(.hang, for: Hist.url("h2"))
    var ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForIDs(["a", "old"], .fresh)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.removedIDs, [], "reported before the new history had loaded")
    ok = await harness.waitForHang()
    XCTAssertTrue(ok)
    harness.fetcher.answer(.file(Hist.history(["old"])))
    ok = await waitUntil { harness.removedIDs == [["b"]] }
    XCTAssertTrue(ok)
    ok = await harness.tick()
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.removedIDs, [["b"]])
  }

  func testAnItemThatLeavesBothListsAtTheSameNameGivesRemovedAtOnce() async throws {
    let harness = try await loaded(manifest: ["a", "b"], history: ["old"])
    harness.serveManifest(Hist.manifest(["a"]))
    let ok = await harness.tick()
    XCTAssertTrue(ok)
    let removed = await waitUntil { harness.removedIDs == [["b"]] }
    XCTAssertTrue(removed)
  }

  func testAHistoryThatKeepsFailingNeverReportsAMovedItemRemovedAndTheRestStillUpdates() async throws {
    let harness = try await loaded(manifest: ["a", "b"], history: ["old"])
    harness.serveManifest(Hist.manifest(["a", "c"], history: "h2", live: ["c"]))
    harness.fetcher.reply(.failure(FetchError.badStatus(404)), for: Hist.url("h2"))
    var ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForIDs(["a", "c", "old"], .fresh)
    XCTAssertTrue(ok)
    ok = await waitUntil { harness.wentLiveIDs == [["c"]] }
    XCTAssertTrue(ok, "a video the first list marks live waited for the history")
    for _ in 0 ..< 6 {
      ok = await harness.tick()
      XCTAssertTrue(ok)
    }
    await settle()
    XCTAssertEqual(harness.removedIDs, [])
    XCTAssertEqual(harness.requests(for: "h2"), 2)
  }

  func testAHistoryThatLoadsAfterFailuresWithoutTheItemReportsItRemovedOnce() async throws {
    let harness = try await loaded(manifest: ["a", "b"], history: ["old"])
    harness.serveManifest(Hist.manifest(["a"], history: "h2"))
    harness.fetcher.reply(.failure(FetchError.badStatus(404)), for: Hist.url("h2"))
    var ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForIDs(["a", "old"], .fresh)
    XCTAssertTrue(ok)
    ok = await waitUntil { harness.requests(for: "h2") == 1 }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.removedIDs, [])
    harness.serveHistory(Hist.history(["old"]), name: "h2")
    for _ in 0 ..< 5 {
      ok = await harness.tick()
      XCTAssertTrue(ok)
    }
    ok = await waitUntil { harness.removedIDs == [["b"]] }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.removedIDs, [["b"]])
  }

  func testALiveBroadcastThatEndsInTheFirstListIsReportedWithoutWaitingForTheHistory() async throws {
    let harness = try StoreHarness(test: self)
    harness.serveManifest(Hist.manifest(["a", "b"], live: ["b"]))
    harness.serveHistory(Hist.history(["old"]))
    harness.store.start()
    var ok = await harness.waitForIDs(["a", "b", "old"], .fresh)
    XCTAssertTrue(ok)
    ok = await harness.waitForSleepers(1)
    XCTAssertTrue(ok)
    harness.serveManifest(Hist.manifest(["a", "b"], history: "h2"))
    harness.fetcher.reply(.hang, for: Hist.url("h2"))
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await waitUntil { harness.events.contains { if case .ended = $0 { true } else { false } } }
    XCTAssertTrue(ok, "the end waited for the history")
  }

  func testASavedHistoryThatLoadsBeforeTheFirstFreshListSendsNoEvents() async throws {
    let history = Hist.history(["old"])
    let probe = ReadingProbe(holding: history)
    let harness = try StoreHarness(online: false, reading: probe.reading, test: self)
    addTeardownBlock { probe.release() }
    try harness.save(Hist.manifest(["a", "b"]))
    try harness.saveHistory(history)
    harness.store.start()
    var ok = await harness.waitForIDs(["a", "b"])
    XCTAssertTrue(ok)
    ok = await waitUntil { probe.isHolding }
    XCTAssertTrue(ok)
    probe.release()
    ok = await harness.waitForIDs(["a", "b", "old"])
    XCTAssertTrue(ok)
    harness.serveManifest(Hist.manifest(["a"], live: ["a"]))
    harness.reachability.set(isOnline: true)
    ok = await harness.waitForIDs(["a", "old"], .fresh)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.events, [])
  }
}
