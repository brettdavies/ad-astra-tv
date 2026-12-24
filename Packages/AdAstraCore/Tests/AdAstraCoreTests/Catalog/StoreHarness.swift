@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class StoreHarness {
  typealias Build = ManifestBuilder

  let time = ManualTime(now: Build.date("2026-12-23T20:00:00Z"))
  let fetcher = StubFetcher()
  let reachability: StubReachability
  let folder: URL
  let corrected: CorrectedTime
  let store: CatalogStore
  private(set) var events: [CatalogEvent] = []
  private var collector: Task<Void, Never>?

  init(
    online: Bool = true, folder: URL? = nil, address: String? = "https://data.example.org/v1/catalog.json",
    reading: (@Sendable (Data) throws -> Catalog)? = nil,
    merging: (@Sendable (Catalog, Catalog?) -> Catalog)? = nil, test: XCTestCase
  ) throws {
    reachability = StubReachability(isOnline: online)
    corrected = CorrectedTime(base: time)
    let folder = folder ?? FileManager.default.temporaryDirectory.appending(path: "store-\(UUID().uuidString)")
    self.folder = folder
    let location = try CatalogLocation(address: address)
    if let reading {
      store = CatalogStore(
        location: location, fetcher: fetcher, time: corrected, reachability: reachability, folder: folder,
        reading: reading, merging: merging ?? CatalogMerge.merged
      )
    } else {
      store = CatalogStore(
        location: location, isDebug: false, fetcher: fetcher, time: corrected, reachability: reachability,
        folder: folder
      )
    }
    let stream = store.events()
    collector = Task { [weak self] in
      for await event in stream { self?.events.append(event) }
    }
    test.addTeardownBlock { @MainActor [store, collector, folder] in
      store.stop()
      collector?.cancel()
      try? FileManager.default.removeItem(at: folder)
    }
  }

  var savedFile: URL { folder.appending(path: CatalogStore.savedFileName) }

  func save(_ data: Data) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try data.write(to: savedFile)
  }

  func serve(_ data: Data, serverDate: Date? = nil) {
    fetcher.reply(.file(data, serverDate: serverDate))
  }

  func waitForSleepers(_ count: Int) async -> Bool {
    await waitUntil { self.time.pendingSleepers == count }
  }

  func waitForState(_ expected: CatalogState) async -> Bool {
    await waitUntil { self.store.state == expected }
  }

  func waitForRequests(_ count: Int) async -> Bool {
    await waitUntil { self.fetcher.requests.count == count }
  }

  func refresh(serving data: Data, after seconds: Double) async throws -> Catalog {
    let next = try catalog(data)
    serve(data)
    var ok = await waitForSleepers(1)
    XCTAssertTrue(ok)
    await time.advance(by: seconds)
    ok = await waitForState(.ready(next, .fresh))
    XCTAssertTrue(ok)
    return next
  }

  func catalog(_ data: Data) throws -> Catalog {
    let hosts = StreamHosts(catalogURL: Build.server, isDebug: false, allowsSampleStreams: false)
    return try CatalogDecoder(hosts: hosts).decode(data)
  }
}
