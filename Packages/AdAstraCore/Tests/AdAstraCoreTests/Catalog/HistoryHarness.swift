@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

enum HistoryBuilder {
  private typealias Build = ManifestBuilder

  static func address(_ name: String = "h1") -> String { "\(Build.serverRoot)/history/\(name).json" }
  static func url(_ name: String = "h1") -> URL { URL(string: address(name))! }

  static func manifest(_ ids: [String], history name: String? = "h1", live: [String] = []) -> Data {
    let videos = ids.map { live.contains($0) ? Build.video($0, ["state": "live", "durationSeconds": nil]) : Build.video($0) }
    return Build.manifest(
      videos: videos, top: ["generatedAt": "2026-12-23T19:59:00Z", "history": name.map(address)]
    )
  }

  static func history(_ ids: [String]) -> Data {
    Build.manifest(videos: ids.map { Build.video($0, ["date": "2026-06-01T10:00:00Z"]) }, top: ["generatedAt": "2026-12-22T10:00:00Z"])
  }

  static let tooLarge = Data(repeating: 0x20, count: CatalogDecoder.maxBytes + 1)
}

final class MergeProbe: @unchecked Sendable {
  private let lock = NSLock()
  private var threads: [Bool] = []

  var ranOnMainThread: [Bool] { lock.withLock { threads } }

  var merging: @Sendable (Catalog, Catalog?) -> Catalog {
    { list, history in
      self.lock.withLock { self.threads.append(Thread.isMainThread) }
      return CatalogMerge.merged(list, history)
    }
  }
}

@MainActor
extension StoreHarness {
  var historyFolder: URL { folder.appending(path: CatalogStore.savedHistoryFolder) }

  var savedHistoryNames: [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: historyFolder.path)) ?? []).sorted()
  }

  var shownCatalog: Catalog? {
    switch store.state {
    case let .ready(catalog, _): catalog
    case let .noConnection(catalog): catalog
    case .waiting, .unavailable: nil
    }
  }

  var shownIDs: [String] {
    shownCatalog?.videos.map(\.id).sorted() ?? []
  }

  var shownFreshness: Freshness? {
    if case let .ready(_, freshness) = store.state { freshness } else { nil }
  }

  var removedIDs: [[String]] {
    events.compactMap { if case let .removed(videos) = $0 { videos.map(\.id).sorted() } else { nil } }
  }

  var wentLiveIDs: [[String]] {
    events.compactMap { if case let .wentLive(videos) = $0 { videos.map(\.id).sorted() } else { nil } }
  }

  func serveManifest(_ data: Data) {
    fetcher.reply(.file(data), for: ManifestBuilder.server)
  }

  func serveHistory(_ data: Data, name: String = "h1") {
    fetcher.reply(.file(data), for: HistoryBuilder.url(name))
  }

  func saveHistory(_ data: Data, name: String = "h1") throws {
    try FileManager.default.createDirectory(at: historyFolder, withIntermediateDirectories: true)
    try data.write(to: historyFolder.appending(path: "\(name).json"))
  }

  func requests(for name: String) -> Int {
    fetcher.requests.filter { $0 == HistoryBuilder.url(name) }.count
  }

  func waitForHang() async -> Bool {
    await waitUntil { self.fetcher.pendingRequests == 1 }
  }

  func waitForIDs(_ ids: [String], _ freshness: Freshness? = nil) async -> Bool {
    await waitUntil { self.shownIDs == ids.sorted() && (freshness == nil || self.shownFreshness == freshness) }
  }

  func tick(_ seconds: Double = 60) async -> Bool {
    await settle()
    guard await waitForSleepers(1) else { return false }
    let before = fetcher.requests.count
    await time.advance(by: seconds)
    return await waitUntil { self.fetcher.requests.count > before }
  }
}
