@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class PhotoListTests: XCTestCase {
  private typealias Build = PhotoBuilder

  private func start(_ harness: StoreHarness, naming ids: [String], list: StubFetcher.Reply) {
    harness.serveManifest(Build.manifest(naming: ids))
    harness.fetcher.reply(list, for: Build.url)
    harness.store.start()
  }

  private func file(_ ids: String...) -> StubFetcher.Reply { .file(Build.file(ids.map { Build.photo($0) })) }

  private func requests(_ harness: StoreHarness) -> Int { harness.fetcher.requests.filter { $0 == Build.url }.count }

  private func shown(_ harness: StoreHarness) -> [String?] {
    harness.shownCatalog?.launches.first.map { harness.store.photos.photos(of: $0).map { $0?.id } } ?? []
  }

  func testALaunchGivesItsPhotosInItsOwnOrderWithAGapForAnUnknownOne() async throws {
    let harness = try StoreHarness(test: self)
    start(harness, naming: ["c", "unknown", "a"], list: file("a", "b", "c"))
    let ok = await waitUntil { self.shown(harness) == ["c", nil, "a"] }
    XCTAssertTrue(ok)
  }

  func testAnUnknownPhotoIsLookedForOnceForEachChangeOfTheNamedPhotos() async throws {
    let harness = try StoreHarness(test: self)
    start(harness, naming: ["a"], list: file("a"))
    var ok = await waitUntil { self.shown(harness) == ["a"] }
    XCTAssertTrue(ok)

    harness.serveManifest(Build.manifest(naming: ["a", "b", "never"]))
    harness.fetcher.reply(file("a", "b"), for: Build.url)
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await waitUntil { self.shown(harness) == ["a", "b", nil] }
    XCTAssertTrue(ok)
    XCTAssertEqual(requests(harness), 2)
    for _ in 1 ... 2 {
      ok = await harness.tick()
      XCTAssertTrue(ok)
    }
    await settle()
    XCTAssertEqual(requests(harness), 2, "the same names asked again")

    harness.serveManifest(Build.manifest(naming: ["b"]))
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await waitUntil { self.shown(harness) == ["b"] }
    XCTAssertTrue(ok)
    XCTAssertEqual(requests(harness), 2, "photos that are all known asked again")
  }

  func testAMissingOrBrokenFileLeavesTheCatalogAndIsTriedAgainAfterFiveMinutes() async throws {
    for reply in [StubFetcher.Reply.failure(FetchError.badStatus(404)), .file(Data("{".utf8))] {
      let harness = try StoreHarness(test: self)
      start(harness, naming: ["a"], list: reply)
      var ok = await waitUntil { harness.store.photos.hasFailed }
      XCTAssertTrue(ok)
      XCTAssertEqual(harness.shownFreshness, .fresh)
      XCTAssertNil(harness.store.photos.photos)

      harness.fetcher.reply(file("a"), for: Build.url)
      ok = await harness.tick()
      XCTAssertTrue(ok)
      await settle()
      XCTAssertEqual(requests(harness), 1)
      ok = await harness.tick(300)
      XCTAssertTrue(ok)
      ok = await waitUntil { self.shown(harness) == ["a"] }
      XCTAssertTrue(ok)
      XCTAssertFalse(harness.store.photos.hasFailed)
    }
  }

  func testTheSavedListServesAStartWithoutAConnection() async throws {
    let first = try StoreHarness(test: self)
    start(first, naming: ["a"], list: file("a"))
    var ok = await waitUntil { self.shown(first) == ["a"] }
    XCTAssertTrue(ok)
    let second = try StoreHarness(online: false, folder: first.folder, test: self)
    second.store.start()
    ok = await waitUntil { self.shown(second) == ["a"] }
    XCTAssertTrue(ok)
  }

  func testACatalogWithoutAListDropsThePhotos() async throws {
    let harness = try StoreHarness(test: self)
    start(harness, naming: ["a"], list: file("a"))
    var ok = await waitUntil { self.shown(harness) == ["a"] }
    XCTAssertTrue(ok)
    harness.serveManifest(Build.manifest(naming: ["a"], address: nil))
    ok = await harness.tick()
    XCTAssertTrue(ok)
    ok = await waitUntil { harness.store.photos.photos == nil }
    XCTAssertTrue(ok)
  }
}
