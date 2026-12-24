@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class CatalogStoreHistorySavedTests: XCTestCase {
  private typealias Hist = HistoryBuilder

  func testADownloadedHistoryIsSavedUnderItsPublishedName() async throws {
    let harness = try StoreHarness(test: self)
    harness.serveManifest(Hist.manifest(["new"]))
    harness.serveHistory(Hist.history(["old"]))
    harness.store.start()
    let ok = await harness.waitForIDs(["new", "old"], .fresh)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.savedHistoryNames, ["h1.json"])
    XCTAssertEqual(try Data(contentsOf: harness.historyFolder.appending(path: "h1.json")), Hist.history(["old"]))
  }

  func testBothLaunchFieldsAreThereAfterAStartFromTheSavedHistoryFile() async throws {
    let harness = try StoreHarness(online: false, test: self)
    let launches: [[String: Any]] = [
      ["id": "l1", "title": "One", "rocket": "falcon-9", "landingSite": "drone-ship"],
      ["id": "l2", "title": "Two", "rocket": "starship"],
    ]
    try harness.save(Hist.manifest(["new"]))
    try harness.saveHistory(
      ManifestBuilder.manifest(videos: [ManifestBuilder.video("old")], launches: launches, top: ["generatedAt": "2026-12-22T10:00:00Z"])
    )
    harness.store.start()
    let ok = await waitUntil { harness.shownIDs == ["new", "old"] }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.shownCatalog?.launches.map(\.rocket), [.falcon9, .starship])
    XCTAssertEqual(harness.shownCatalog?.launches.map(\.landingSite), [.droneShip, nil])
  }

  func testAReplacementLeavesOneFileInTheFolder() async throws {
    let harness = try StoreHarness(test: self)
    try harness.saveHistory(Hist.history(["stale"]), name: "stray")
    harness.serveManifest(Hist.manifest(["new"]))
    harness.serveHistory(Hist.history(["old"]))
    harness.store.start()
    var ok = await harness.waitForIDs(["new", "old"], .fresh)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.savedHistoryNames, ["h1.json"])
    harness.serveManifest(Hist.manifest(["new"], history: "h2"))
    harness.serveHistory(Hist.history(["older"]), name: "h2")
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForIDs(["new", "older"], .fresh)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.savedHistoryNames, ["h2.json"])
  }

  func testAFailedDownloadLeavesTheOlderSavedFile() async throws {
    let harness = try StoreHarness(test: self)
    try harness.saveHistory(Hist.history(["old"]))
    harness.serveManifest(Hist.manifest(["new"], history: "h2"))
    harness.fetcher.reply(.failure(FetchError.badStatus(404)), for: Hist.url("h2"))
    harness.store.start()
    var ok = await harness.waitForIDs(["new", "old"], .fresh)
    XCTAssertTrue(ok)
    ok = await waitUntil { harness.requests(for: "h2") == 1 }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.savedHistoryNames, ["h1.json"])
  }

  func testTheSavedHistoryIsUsedAtStartAndItsNameIsNotDownloadedAgain() async throws {
    let harness = try StoreHarness(test: self)
    try harness.save(Hist.manifest(["new"]))
    try harness.saveHistory(Hist.history(["old"]))
    harness.serveManifest(Hist.manifest(["new"]))
    harness.store.start()
    let ok = await harness.waitForIDs(["new", "old"], .fresh)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.requests(for: "h1"), 0)
    XCTAssertEqual(harness.savedHistoryNames, ["h1.json"])
  }

  func testTheManifestPublishesWithoutWaitingForTheSavedHistory() async throws {
    let history = Hist.history(["old"])
    let probe = ReadingProbe(holding: history)
    let harness = try StoreHarness(reading: probe.reading, test: self)
    addTeardownBlock { probe.release() }
    try harness.saveHistory(history)
    harness.serveManifest(Hist.manifest(["new"]))
    harness.store.start()
    var ok = await harness.waitForIDs(["new"], .fresh)
    XCTAssertTrue(ok)
    ok = await waitUntil { probe.isHolding }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.shownIDs, ["new"])
    probe.release()
    ok = await harness.waitForIDs(["new", "old"], .fresh)
    XCTAssertTrue(ok)
  }

  func testOfflineWithBothSavedCopiesShowsBoth() async throws {
    let harness = try StoreHarness(online: false, test: self)
    try harness.save(Hist.manifest(["new"]))
    try harness.saveHistory(Hist.history(["old"]))
    harness.store.start()
    let ok = await waitUntil { harness.shownIDs == ["new", "old"] }
    XCTAssertTrue(ok)
    guard case .noConnection(.some) = harness.store.state else { return XCTFail("\(harness.store.state)") }
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
  }

  func testOfflineWithOnlyTheManifestShowsTheRecentItems() async throws {
    let harness = try StoreHarness(online: false, test: self)
    try harness.save(Hist.manifest(["new"]))
    harness.store.start()
    let ok = await waitUntil { harness.shownIDs == ["new"] }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.shownIDs, ["new"])
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
  }

  func testAManifestWithoutAHistoryDropsTheOldItemsAndTheSavedFile() async throws {
    let harness = try StoreHarness(test: self)
    harness.serveManifest(Hist.manifest(["new"]))
    harness.serveHistory(Hist.history(["old"]))
    harness.store.start()
    var ok = await harness.waitForIDs(["new", "old"], .fresh)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.savedHistoryNames, ["h1.json"])
    harness.serveManifest(Hist.manifest(["new"], history: nil))
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForIDs(["new"], .fresh)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.savedHistoryNames, [])
    XCTAssertFalse(FileManager.default.fileExists(atPath: harness.historyFolder.path))
  }

  func testASavedHistoryNeverComesBackAfterAManifestWithoutOne() async throws {
    let harness = try StoreHarness(test: self)
    try harness.saveHistory(Hist.history(["old"]))
    harness.serveManifest(Hist.manifest(["new"], history: nil))
    harness.store.start()
    var ok = await harness.waitForIDs(["new"], .fresh)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.shownIDs, ["new"])
    ok = await waitUntil { harness.savedHistoryNames.isEmpty }
    XCTAssertTrue(ok)
  }

  func testTheFileIsReadDecodedAndMergedOffTheMainThread() async throws {
    let history = Hist.history(["old"])
    let reading = ReadingProbe()
    let merging = MergeProbe()
    let harness = try StoreHarness(reading: reading.reading, merging: merging.merging, test: self)
    try harness.save(Hist.manifest(["new"]))
    try harness.saveHistory(history)
    harness.serveManifest(Hist.manifest(["new"], history: "h2"))
    harness.serveHistory(Hist.history(["older"]), name: "h2")
    harness.store.start()
    let ok = await harness.waitForIDs(["new", "older"], .fresh)
    XCTAssertTrue(ok)
    XCTAssertGreaterThanOrEqual(reading.ranOnMainThread.count, 4)
    XCTAssertFalse(reading.ranOnMainThread.contains(true))
    XCTAssertFalse(merging.ranOnMainThread.isEmpty)
    XCTAssertFalse(merging.ranOnMainThread.contains(true))
  }
}
