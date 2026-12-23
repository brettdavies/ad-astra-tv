import AdAstraTestSupport
import XCTest

@testable import AdAstraCore

@MainActor
final class CatalogStoreOpeningTests: XCTestCase {
  private typealias B = ManifestBuilder

  func testNoAnswerForThreeSecondsWithASavedCopyPublishesItAtExactlyThree() async throws {
    let harness = try StoreHarness(test: self)
    try harness.save(B.listing(["saved"]))
    harness.fetcher.reply(.hang)
    harness.store.start()
    let saved = try harness.catalog(B.listing(["saved"]))
    var waiting = await harness.waitForSleepers(2)
    XCTAssertTrue(waiting)
    await harness.time.advance(by: 2.9)
    XCTAssertEqual(harness.store.state, .waiting)
    await harness.time.advance(by: 0.1)
    waiting = await harness.waitForState(.ready(saved, .saved))
    XCTAssertTrue(waiting)
  }

  func testAnAnswerAtTwoPointNineNeverPublishesTheSavedCopy() async throws {
    let harness = try StoreHarness(test: self)
    try harness.save(B.listing(["saved"]))
    harness.fetcher.reply(.hang)
    harness.store.start()
    var ok = await harness.waitForSleepers(2)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 2.9)
    XCTAssertEqual(harness.store.state, .waiting)
    harness.fetcher.answer(.file(B.listing(["fresh"])))
    ok = await harness.waitForState(.ready(try harness.catalog(B.listing(["fresh"])), .fresh))
    XCTAssertTrue(ok)
    await harness.time.advance(by: 0.2)
    await harness.time.advance(by: 5)
    XCTAssertEqual(harness.store.state, .ready(try harness.catalog(B.listing(["fresh"])), .fresh))
  }

  func testNoAnswerWithNothingSavedIsUnavailableAtTenSeconds() async throws {
    let harness = try StoreHarness(test: self)
    harness.fetcher.reply(.hang)
    harness.store.start()
    var ok = await harness.waitForSleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 3)
    await harness.time.advance(by: 6.9)
    XCTAssertEqual(harness.store.state, .waiting)
    await harness.time.advance(by: 0.1)
    ok = await harness.waitForState(.unavailable)
    XCTAssertTrue(ok)
  }

  func testTheSavedCopyStaysAfterTheRequestTimesOutAndTheRequestIsDropped() async throws {
    let harness = try StoreHarness(test: self)
    try harness.save(B.listing(["saved"]))
    harness.fetcher.reply(.hang)
    harness.store.start()
    var ok = await harness.waitForSleepers(2)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 3)
    await harness.time.advance(by: 7)
    ok = await waitUntil { harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.store.state, .ready(try harness.catalog(B.listing(["saved"])), .saved))
  }

  func testAFailedRequestAtOnceFallsBackToTheSavedCopyOrUnavailable() async throws {
    let withSaved = try StoreHarness(test: self)
    try withSaved.save(B.listing(["saved"]))
    withSaved.fetcher.reply(.failure(URLError(.cannotConnectToHost)))
    withSaved.store.start()
    var ok = await withSaved.waitForState(.ready(try withSaved.catalog(B.listing(["saved"])), .saved))
    XCTAssertTrue(ok)
    let bare = try StoreHarness(test: self)
    bare.fetcher.reply(.failure(FetchError.badStatus(503)))
    bare.store.start()
    ok = await bare.waitForState(.unavailable)
    XCTAssertTrue(ok)
  }

  func testAFreshCopyIsSavedAndReadBackByTheNextStore() async throws {
    let payload = B.listing(["a", "b"])
    let first = try StoreHarness(test: self)
    first.serve(payload)
    first.store.start()
    var ok = await first.waitForState(.ready(try first.catalog(payload), .fresh))
    XCTAssertTrue(ok)
    XCTAssertEqual(try Data(contentsOf: first.savedFile), payload)
    let second = try StoreHarness(folder: first.folder, test: self)
    second.fetcher.reply(.hang)
    second.store.start()
    ok = await second.waitForSleepers(2)
    XCTAssertTrue(ok)
    await second.time.advance(by: 3)
    ok = await second.waitForState(.ready(try second.catalog(payload), .saved))
    XCTAssertTrue(ok)
  }

  func testABrokenAnswerNeverReplacesAGoodSavedCopy() async throws {
    let broken: [Data] = [
      B.manifest(top: ["schemaVersion": 2]), Data("not json".utf8), B.manifest(top: ["videos": nil]),
    ]
    let good = B.listing(["good"])
    for answer in broken {
      let harness = try StoreHarness(test: self)
      try harness.save(good)
      harness.serve(answer)
      harness.store.start()
      let ok = await harness.waitForState(.ready(try harness.catalog(good), .saved))
      XCTAssertTrue(ok)
      XCTAssertEqual(try Data(contentsOf: harness.savedFile), good)
    }
  }

  func testABrokenAnswerWithNothingSavedIsUnavailableAndSavesNothing() async throws {
    let harness = try StoreHarness(test: self)
    harness.serve(B.manifest(top: ["schemaVersion": 2]))
    harness.store.start()
    let ok = await harness.waitForState(.unavailable)
    XCTAssertTrue(ok)
    XCTAssertFalse(FileManager.default.fileExists(atPath: harness.savedFile.path))
  }

  func testASavedCopyElevenMinutesOldHidesItsLiveVideoAndNineMinutesKeepsIt() async throws {
    for (generatedAt, shown) in [("2026-12-23T19:49:00Z", false), ("2026-12-23T19:51:00Z", true)] {
      let harness = try StoreHarness(test: self)
      try harness.save(B.listing(["now", "past"], generatedAt: generatedAt, live: ["now"]))
      harness.fetcher.reply(.hang)
      harness.store.start()
      var ok = await harness.waitForSleepers(2)
      XCTAssertTrue(ok)
      await harness.time.advance(by: 3)
      ok = await waitUntil { harness.store.state != .waiting }
      XCTAssertTrue(ok)
      guard case .ready(let catalog, .saved) = harness.store.state else { return XCTFail("not ready") }
      let ids = VideoList.videos(in: catalog, filters: VideoFilters(), now: harness.corrected.now).map(\.id)
      XCTAssertEqual(ids, shown ? ["now", "past"] : ["past"])
    }
  }

  func testAnAnswerOverTheSizeLimitKeepsTheSavedCopyAndTheClock() async throws {
    let good = B.listing(["good"])
    let harness = try StoreHarness(test: self)
    try harness.save(good)
    harness.serve(good + Data(repeating: 0x20, count: CatalogDecoder.maxBytes), serverDate: B.date("2026-12-23T19:00:00Z"))
    harness.store.start()
    let ok = await harness.waitForState(.ready(try harness.catalog(good), .saved))
    XCTAssertTrue(ok)
    XCTAssertEqual(try Data(contentsOf: harness.savedFile), good)
    XCTAssertEqual(harness.corrected.offsetSeconds, 0)
  }

  func testTheServersDateIsIgnoredWhenTheBodyDoesNotDecode() async throws {
    let harness = try StoreHarness(test: self)
    harness.serve(Data("not json".utf8), serverDate: B.date("2026-12-23T19:00:00Z"))
    harness.store.start()
    var ok = await harness.waitForState(.unavailable)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.corrected.offsetSeconds, 0)
    harness.serve(B.listing(["a"]), serverDate: B.date("2026-12-23T19:00:00Z"))
    harness.store.refresh()
    ok = await waitUntil { harness.corrected.offsetSeconds != 0 }
    XCTAssertTrue(ok)
  }
}
