import AdAstraTestSupport
import XCTest

@testable import AdAstraCore

@MainActor
final class CatalogEventTests: XCTestCase {
  private typealias B = ManifestBuilder

  private var serial = 0

  private func manifest(_ videos: [[String: Any]]) -> Data {
    serial += 1
    let generatedAt = String(format: "2026-12-23T19:%02d:00Z", serial)
    return B.manifest(videos: videos, top: ["refreshSeconds": 30, "generatedAt": generatedAt])
  }

  private func live(_ id: String, at date: String = "2026-12-23T19:00:00Z") -> [String: Any] {
    B.video(id, ["state": "live", "durationSeconds": nil, "date": date])
  }

  private func started(_ harness: StoreHarness, serving videos: [[String: Any]]) async throws {
    let first = manifest(videos)
    harness.serve(first)
    harness.store.start()
    let ok = await harness.waitForState(.ready(try harness.catalog(first), .fresh))
    XCTAssertTrue(ok)
  }

  func testAVideoTurningLiveSendsOneEventAndNotAgainAtTheNextRefresh() async throws {
    let harness = try StoreHarness(test: self)
    try await started(harness, serving: [B.video("a")])
    _ = try await harness.refresh(serving: manifest([live("a")]), after: 30)
    var ok = await waitUntil { harness.events.count == 1 }
    XCTAssertTrue(ok)
    _ = try await harness.refresh(serving: manifest([live("a")]), after: 30)
    await settle()
    XCTAssertEqual(harness.events.count, 1)
    guard case .wentLive(let videos) = harness.events.first else { return XCTFail("\(harness.events)") }
    XCTAssertEqual(videos.map(\.id), ["a"])
    ok = harness.fetcher.requests.count == 3
    XCTAssertTrue(ok)
  }

  func testTheFirstCopyAndASavedCopySendNoEvents() async throws {
    let harness = try StoreHarness(test: self)
    try harness.save(manifest([B.video("a")]))
    try await started(harness, serving: [live("a"), live("b")])
    await settle()
    XCTAssertTrue(harness.events.isEmpty)
  }

  func testSeveralGoingLiveTogetherAreOneEventNewestFirst() async throws {
    let harness = try StoreHarness(test: self)
    try await started(harness, serving: [B.video("a"), B.video("b"), B.video("c")])
    let now = manifest([
      live("a", at: "2026-12-23T18:00:00Z"), live("b", at: "2026-12-23T19:30:00Z"), B.video("c"),
      live("d", at: "2026-12-23T19:00:00Z"),
    ])
    _ = try await harness.refresh(serving: now, after: 30)
    let ok = await waitUntil { harness.events.count == 1 }
    XCTAssertTrue(ok)
    guard case .wentLive(let videos) = harness.events.first else { return XCTFail("\(harness.events)") }
    XCTAssertEqual(videos.map(\.id), ["b", "d", "a"])
  }

  func testAnEndedBroadcastAndARemovedVideoEachSendTheirOwnEvent() async throws {
    let harness = try StoreHarness(test: self)
    try await started(harness, serving: [live("a"), B.video("b"), B.video("c")])
    _ = try await harness.refresh(serving: manifest([B.video("a"), B.video("c")]), after: 30)
    let ok = await waitUntil { harness.events.count == 2 }
    XCTAssertTrue(ok)
    XCTAssertEqual(
      harness.events.map { event -> String in
        switch event {
        case .wentLive(let v): "live " + v.map(\.id).joined()
        case .ended(let v): "ended " + v.map(\.id).joined()
        case .removed(let v): "removed " + v.map(\.id).joined()
        }
      }.sorted(), ["ended a", "removed b"])
  }

  func testALiveVideoThatDisappearsIsRemovedNotEnded() async throws {
    let harness = try StoreHarness(test: self)
    try await started(harness, serving: [live("a")])
    _ = try await harness.refresh(serving: manifest([]), after: 30)
    let ok = await waitUntil { !harness.events.isEmpty }
    XCTAssertTrue(ok)
    await settle()
    guard case .removed(let videos) = harness.events.first, harness.events.count == 1 else {
      return XCTFail("\(harness.events)")
    }
    XCTAssertEqual(videos.map(\.id), ["a"])
  }

  func testChangesBetweenTwoCatalogsIsAPureFunction() throws {
    let old = try CatalogDecoder(hosts: B.hosts()).decode(manifest([B.video("a"), live("b")]))
    let new = try CatalogDecoder(hosts: B.hosts()).decode(manifest([live("a"), live("b")]))
    XCTAssertEqual(CatalogEvent.changes(from: old, to: new).count, 1)
    XCTAssertTrue(CatalogEvent.changes(from: new, to: new).isEmpty)
  }
}
