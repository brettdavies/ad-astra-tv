import AdAstraTestSupport
import XCTest

@testable import AdAstraCore

@MainActor
final class CatalogEventTests: XCTestCase {
  private typealias B = ManifestBuilder

  private func manifest(_ videos: [[String: Any]]) -> Data {
    B.manifest(videos: videos, top: ["refreshSeconds": 30])
  }

  private func live(_ id: String, at date: String = "2026-12-23T19:00:00Z") -> [String: Any] {
    B.video(id, ["state": "live", "durationSeconds": nil, "date": date])
  }

  private func refresh(_ harness: StoreHarness, _ data: Data, requests: Int) async throws {
    harness.serve(data)
    let slept = await harness.waitForSleepers(1)
    XCTAssertTrue(slept)
    await harness.time.advance(by: 30)
    let asked = await harness.waitForRequests(requests)
    XCTAssertTrue(asked)
    let settled = await harness.waitForSleepers(1)
    XCTAssertTrue(settled)
  }

  func testAVideoTurningLiveSendsOneEventAndNotAgainAtTheNextRefresh() async throws {
    let harness = try StoreHarness(test: self)
    harness.serve(manifest([B.video("a")]))
    harness.store.start()
    var ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    try await refresh(harness, manifest([live("a")]), requests: 2)
    ok = await waitUntil { harness.events.count == 1 }
    XCTAssertTrue(ok)
    try await refresh(harness, manifest([live("a")]), requests: 3)
    XCTAssertEqual(harness.events.count, 1)
    guard case .wentLive(let videos) = harness.events.first else { return XCTFail("\(harness.events)") }
    XCTAssertEqual(videos.map(\.id), ["a"])
  }

  func testTheFirstCopyAndASavedCopySendNoEvents() async throws {
    let harness = try StoreHarness(test: self)
    try harness.save(manifest([B.video("a")]))
    harness.serve(manifest([live("a"), live("b")]))
    harness.store.start()
    let ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    let fresh = await waitUntil { harness.store.state != .waiting }
    XCTAssertTrue(fresh)
    XCTAssertTrue(harness.events.isEmpty)
  }

  func testSeveralGoingLiveTogetherAreOneEventNewestFirst() async throws {
    let harness = try StoreHarness(test: self)
    harness.serve(manifest([B.video("a"), B.video("b"), B.video("c")]))
    harness.store.start()
    var ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    let now = manifest([
      live("a", at: "2026-12-23T18:00:00Z"), live("b", at: "2026-12-23T19:30:00Z"), B.video("c"),
      live("d", at: "2026-12-23T19:00:00Z"),
    ])
    try await refresh(harness, now, requests: 2)
    ok = await waitUntil { harness.events.count == 1 }
    XCTAssertTrue(ok)
    guard case .wentLive(let videos) = harness.events.first else { return XCTFail("\(harness.events)") }
    XCTAssertEqual(videos.map(\.id), ["b", "d", "a"])
  }

  func testAnEndedBroadcastAndARemovedVideoEachSendTheirOwnEvent() async throws {
    let harness = try StoreHarness(test: self)
    harness.serve(manifest([live("a"), B.video("b"), B.video("c")]))
    harness.store.start()
    var ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    try await refresh(harness, manifest([B.video("a"), B.video("c")]), requests: 2)
    ok = await waitUntil { harness.events.count == 2 }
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
    harness.serve(manifest([live("a")]))
    harness.store.start()
    var ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    try await refresh(harness, manifest([]), requests: 2)
    ok = await waitUntil { !harness.events.isEmpty }
    XCTAssertTrue(ok)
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
