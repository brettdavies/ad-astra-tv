@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class CatalogEventTests: XCTestCase {
  private typealias Build = ManifestBuilder

  private var serial = 0

  private func manifest(_ videos: [[String: Any]]) -> Data {
    serial += 1
    let generatedAt = String(format: "2026-12-23T19:%02d:00Z", serial)
    return Build.manifest(videos: videos, top: ["refreshSeconds": 30, "generatedAt": generatedAt])
  }

  private func live(_ id: String, at date: String = "2026-12-23T19:00:00Z") -> [String: Any] {
    Build.video(id, ["state": "live", "durationSeconds": nil, "date": date])
  }

  private func started(_ harness: StoreHarness, serving videos: [[String: Any]]) async throws {
    let first = manifest(videos)
    harness.serve(first)
    harness.store.start()
    let ok = try await harness.waitForState(.ready(harness.catalog(first), .fresh))
    XCTAssertTrue(ok)
  }

  func testAVideoTurningLiveSendsOneEventAndNotAgainAtTheNextRefresh() async throws {
    let harness = try StoreHarness(test: self)
    try await started(harness, serving: [Build.video("a")])
    _ = try await harness.refresh(serving: manifest([live("a")]), after: 30)
    var ok = await waitUntil { harness.events.count == 1 }
    XCTAssertTrue(ok)
    _ = try await harness.refresh(serving: manifest([live("a")]), after: 30)
    await settle()
    XCTAssertEqual(harness.events.count, 1)
    guard case let .wentLive(videos) = harness.events.first else { return XCTFail("\(harness.events)") }
    XCTAssertEqual(videos.map(\.id), ["a"])
    ok = harness.fetcher.requests.count == 3
    XCTAssertTrue(ok)
  }

  func testTheFirstCopyAndASavedCopySendNoEvents() async throws {
    let harness = try StoreHarness(test: self)
    try harness.save(manifest([Build.video("a")]))
    try await started(harness, serving: [live("a"), live("b")])
    await settle()
    XCTAssertTrue(harness.events.isEmpty)
  }

  func testSeveralGoingLiveTogetherAreOneEventNewestFirst() async throws {
    let harness = try StoreHarness(test: self)
    try await started(harness, serving: [Build.video("a"), Build.video("b"), Build.video("c")])
    let now = manifest([
      live("a", at: "2026-12-23T18:00:00Z"), live("b", at: "2026-12-23T19:30:00Z"), Build.video("c"),
      live("d", at: "2026-12-23T19:00:00Z"),
    ])
    _ = try await harness.refresh(serving: now, after: 30)
    let ok = await waitUntil { harness.events.count == 1 }
    XCTAssertTrue(ok)
    guard case let .wentLive(videos) = harness.events.first else { return XCTFail("\(harness.events)") }
    XCTAssertEqual(videos.map(\.id), ["b", "d", "a"])
  }

  func testAnEndedBroadcastAndARemovedVideoEachSendTheirOwnEvent() async throws {
    let harness = try StoreHarness(test: self)
    try await started(harness, serving: [live("a"), Build.video("b"), Build.video("c")])
    _ = try await harness.refresh(serving: manifest([Build.video("a"), Build.video("c")]), after: 30)
    let ok = await waitUntil { harness.events.count == 2 }
    XCTAssertTrue(ok)
    XCTAssertEqual(
      harness.events.map { event -> String in
        switch event {
        case let .wentLive(v): "live " + v.map(\.id).joined()
        case let .ended(v): "ended " + v.map(\.id).joined()
        case let .removed(v): "removed " + v.map(\.id).joined()
        }
      }.sorted(), ["ended a", "removed b"]
    )
  }

  func testALiveVideoThatDisappearsIsRemovedNotEnded() async throws {
    let harness = try StoreHarness(test: self)
    try await started(harness, serving: [live("a")])
    _ = try await harness.refresh(serving: manifest([]), after: 30)
    let ok = await waitUntil { !harness.events.isEmpty }
    XCTAssertTrue(ok)
    await settle()
    guard case let .removed(videos) = harness.events.first, harness.events.count == 1 else {
      return XCTFail("\(harness.events)")
    }
    XCTAssertEqual(videos.map(\.id), ["a"])
  }

  func testChangesBetweenTwoCatalogsIsAPureFunction() throws {
    let old = try CatalogDecoder(hosts: Build.hosts()).decode(manifest([Build.video("a"), live("b")]))
    let new = try CatalogDecoder(hosts: Build.hosts()).decode(manifest([live("a"), live("b")]))
    XCTAssertEqual(CatalogEvent.changes(from: old, to: new).count, 1)
    XCTAssertTrue(CatalogEvent.changes(from: new, to: new).isEmpty)
  }
}
