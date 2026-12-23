@testable import AdAstraCore
import AdAstraTestSupport
import Observation
import XCTest

@MainActor
final class LaunchStoreHarness {
  let time = ManualTime(now: Fixture.date("2026-12-23T20:00:00Z"))
  let fetcher = StubFetcher()
  let corrected: CorrectedTime
  let store: LaunchStore
  let launchURL = URL(string: "https://data.example.org/v1/launches/launch-a.json")!
  let otherURL = URL(string: "https://data.example.org/v1/launches/launch-b.json")!
  let momentsURL = URL(string: "https://data.example.org/v1/videos/talk-1/moments.json")!

  init(address: String? = "https://data.example.org/v1/catalog.json", test: XCTestCase) throws {
    corrected = CorrectedTime(base: time)
    store = try LaunchStore(location: CatalogLocation(address: address), fetcher: fetcher, time: corrected)
    test.addTeardownBlock { @MainActor [store] in
      store.release(launch: "launch-a")
      store.release(launch: "launch-b")
      store.release(moments: "talk-1")
    }
  }

  func launch(_ id: String = "launch-a", refresh: Int = 5) -> Data {
    Fixture.launchJSON(["id": id, "refreshSeconds": refresh])
  }

  var momentsData: Data {
    Fixture.json(["schemaVersion": 1, "videoId": "talk-1", "moments": [["title": "Opening", "at": 0]]])
  }

  func serve(_ data: Data, for url: URL? = nil, serverDate: Date? = nil) {
    fetcher.reply(.file(data, serverDate: serverDate), for: url)
  }

  func requests(_ count: Int) async -> Bool { await waitUntil { self.fetcher.requests.count == count } }
  func sleepers(_ count: Int) async -> Bool { await waitUntil { self.time.pendingSleepers == count } }
  func file(_ id: String = "launch-a") async -> Bool { await waitUntil { self.store.launchFile(id) != nil } }
}
