@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class CatalogStoreHistoryTests: XCTestCase {
  private typealias Hist = HistoryBuilder

  private func started(_ harness: StoreHarness, manifest: Data, history: Data? = nil) {
    harness.serveManifest(manifest)
    if let history { harness.serveHistory(history) }
    harness.store.start()
  }

  func testTheFirstListShowsAtOnceAndTheHistoryJoinsWhenItAnswers() async throws {
    let harness = try StoreHarness(test: self)
    harness.fetcher.reply(.hang, for: Hist.url())
    started(harness, manifest: Hist.manifest(["new"]))
    var ok = await harness.waitForIDs(["new"], .fresh)
    XCTAssertTrue(ok)
    ok = await harness.waitForHang()
    XCTAssertTrue(ok)
    harness.fetcher.answer(.file(Hist.history(["old1", "old2"])))
    ok = await harness.waitForIDs(["new", "old1", "old2"], .fresh)
    XCTAssertTrue(ok)
  }

  func testTheFirstListStaysWhenTheHistoryNeverAnswersAndTheTenSecondLimitEndsTheWait() async throws {
    let harness = try StoreHarness(test: self)
    harness.fetcher.reply(.hang, for: Hist.url())
    started(harness, manifest: Hist.manifest(["new"]))
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    ok = await harness.waitForSleepers(2)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 9.9)
    XCTAssertEqual(harness.fetcher.pendingRequests, 1)
    await harness.time.advance(by: 0.1)
    ok = await waitUntil { harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.shownIDs, ["new"])
    XCTAssertEqual(harness.shownFreshness, .fresh)
  }

  func testANewNameIsDownloadedOnceAndTheSameNameAtTheNextRefreshIsNot() async throws {
    let harness = try StoreHarness(test: self)
    started(harness, manifest: Hist.manifest(["new"]), history: Hist.history(["old"]))
    var ok = await harness.waitForIDs(["new", "old"], .fresh)
    XCTAssertTrue(ok)
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForSleepers(1)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.requests(for: "h1"), 1)

    harness.serveManifest(Hist.manifest(["new"], history: "h2"))
    harness.serveHistory(Hist.history(["older"]), name: "h2")
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForIDs(["new", "older"], .fresh)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.requests(for: "h2"), 1)
    ok = await harness.tick()
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.requests(for: "h2"), 1)
  }

  func testANewerNameReplacesARunningDownloadAndTheSameNameDoesNotStartASecond() async throws {
    let harness = try StoreHarness(test: self)
    harness.fetcher.reply(.hang, for: Hist.url("h1"))
    started(harness, manifest: Hist.manifest(["new"], history: "h1"))
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    await harness.store.refresh()
    XCTAssertEqual(harness.requests(for: "h1"), 1)
    XCTAssertEqual(harness.fetcher.pendingRequests, 1)

    harness.serveManifest(Hist.manifest(["new"], history: "h2"))
    harness.serveHistory(Hist.history(["older"]), name: "h2")
    await harness.store.refresh()
    ok = await harness.waitForIDs(["new", "older"], .fresh)
    XCTAssertTrue(ok)
    ok = await waitUntil { harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok, "the first download was not cancelled")
  }

  func testAFailedHistoryKeepsTheRecentItemsAndAnOlderHistoryAndRetriesAfterFiveMinutes() async throws {
    let failures: [(String, StubFetcher.Reply)] = [
      ("missing", .failure(FetchError.badStatus(404))),
      ("broken", .file(Data("{".utf8))),
      ("too large", .file(Hist.tooLarge)),
      ("over the limit", .failure(FetchError.tooLarge)),
    ]
    for (label, failure) in failures {
      let harness = try StoreHarness(test: self)
      started(harness, manifest: Hist.manifest(["new"]), history: Hist.history(["old"]))
      var ok = await harness.waitForIDs(["new", "old"], .fresh)
      XCTAssertTrue(ok, label)
      ok = await harness.waitForSleepers(1)
      XCTAssertTrue(ok, label)

      harness.serveManifest(Hist.manifest(["newer"], history: "h2"))
      harness.fetcher.reply(failure, for: Hist.url("h2"))
      ok = await harness.tick()
      XCTAssertTrue(ok, label)
      ok = await harness.waitForIDs(["newer", "old"], .fresh)
      XCTAssertTrue(ok, label)
      ok = await waitUntil { harness.requests(for: "h2") == 1 }
      XCTAssertTrue(ok, label)
      await settle()
      for _ in 0 ..< 4 {
        ok = await harness.tick()
        XCTAssertTrue(ok, label)
      }
      await settle()
      XCTAssertEqual(harness.requests(for: "h2"), 1, "\(label): tried again before 5 minutes")
      XCTAssertEqual(harness.shownIDs, ["newer", "old"], label)

      harness.serveHistory(Hist.history(["older"]), name: "h2")
      ok = await harness.tick()
      XCTAssertTrue(ok, label)
      ok = await harness.waitForIDs(["newer", "older"], .fresh)
      XCTAssertTrue(ok, "\(label): no second try at 5 minutes")
      XCTAssertEqual(harness.requests(for: "h2"), 2, label)
    }
  }

  func testADifferentNameIsTriedAtOnceAfterAFailure() async throws {
    let harness = try StoreHarness(test: self)
    started(harness, manifest: Hist.manifest(["new"]))
    var ok = await waitUntil { harness.requests(for: "h1") == 1 }
    XCTAssertTrue(ok)
    ok = await harness.waitForSleepers(1)
    XCTAssertTrue(ok)
    harness.serveManifest(Hist.manifest(["new"], history: "h2"))
    harness.serveHistory(Hist.history(["older"]), name: "h2")
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForIDs(["new", "older"], .fresh)
    XCTAssertTrue(ok)
  }

  func testGoingOfflineCancelsTheDownloadWithoutCountingItAsAFailure() async throws {
    let harness = try StoreHarness(test: self)
    harness.fetcher.reply(.hang, for: Hist.url())
    started(harness, manifest: Hist.manifest(["new"]))
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    harness.reachability.set(isOnline: false)
    ok = await waitUntil { harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok)
    harness.serveHistory(Hist.history(["old"]))
    harness.reachability.set(isOnline: true)
    ok = await harness.waitForIDs(["new", "old"], .fresh)
    XCTAssertTrue(ok, "the history was not tried again as soon as the connection came back")
  }

  func testStopCancelsARunningDownload() async throws {
    let harness = try StoreHarness(test: self)
    harness.fetcher.reply(.hang, for: Hist.url())
    started(harness, manifest: Hist.manifest(["new"]))
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    harness.store.stop()
    ok = await waitUntil { harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok)
    ok = await harness.waitForSleepers(0)
    XCTAssertTrue(ok)
  }

  func testAHistoryThatArrivesAfterAFailedRefreshKeepsTheSavedMark() async throws {
    let harness = try StoreHarness(test: self)
    harness.fetcher.reply(.hang, for: Hist.url())
    started(harness, manifest: Hist.manifest(["new"]))
    var ok = await harness.waitForRequests(2)
    XCTAssertTrue(ok)
    harness.fetcher.reply(.failure(URLError(.timedOut)), for: ManifestBuilder.server)
    await harness.store.refresh()
    ok = await harness.waitForIDs(["new"], .saved)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.requests(for: "h1"), 1, "a refresh restarted the download")
    ok = await harness.waitForHang()
    XCTAssertTrue(ok)
    harness.fetcher.answer(.file(Hist.history(["old"])))
    ok = await harness.waitForIDs(["new", "old"], .saved)
    XCTAssertTrue(ok)
  }

  func testAManifestThatNamesTheLoadedFileAgainStopsTheDownloadOfAnotherName() async throws {
    let harness = try StoreHarness(test: self)
    started(harness, manifest: Hist.manifest(["a"]), history: Hist.history(["old"]))
    var ok = await harness.waitForIDs(["a", "old"], .fresh)
    XCTAssertTrue(ok)
    harness.serveManifest(Hist.manifest(["a"], history: "h2"))
    harness.fetcher.reply(.hang, for: Hist.url("h2"))
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await harness.waitForHang()
    XCTAssertTrue(ok)
    harness.serveManifest(Hist.manifest(["a"]))
    await harness.store.refresh()
    ok = await waitUntil { harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok, "the download of the other name kept running")
    harness.fetcher.answer(.file(Hist.history(["other"])))
    await settle()
    XCTAssertEqual(harness.shownIDs, ["a", "old"])
    XCTAssertEqual(harness.savedHistoryNames, ["h1.json"])
  }
}
