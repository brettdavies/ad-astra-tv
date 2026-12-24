@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

final class ReadingProbe: @unchecked Sendable {
  private let lock = NSLock()
  private let gate = DispatchSemaphore(value: 0)
  private let decoder = CatalogDecoder(hosts: ManifestBuilder.hosts())
  private let held: Data?
  private var open = false
  private var waiting = false
  private var expired = false
  private var threads: [Bool] = []

  init(holding held: Data? = nil) {
    self.held = held
  }

  var reading: @Sendable (Data) throws -> Catalog {
    { try self.read($0) }
  }

  var ranOnMainThread: [Bool] { lock.withLock { threads } }
  var isHolding: Bool { lock.withLock { waiting } }
  var timedOut: Bool { lock.withLock { expired } }

  func release() {
    lock.withLock { open = true }
    gate.signal()
  }

  private func read(_ data: Data) throws -> Catalog {
    lock.withLock { threads.append(Thread.isMainThread) }
    if data == held { hold() }
    return try decoder.decode(data)
  }

  private func hold() {
    let mustWait = lock.withLock { () -> Bool in
      guard !open else { return false }
      waiting = true
      return true
    }
    guard mustWait else { return }
    let outcome = gate.wait(timeout: .now() + 5)
    lock.withLock {
      waiting = false
      if outcome == .timedOut { expired = true }
    }
  }
}

@MainActor
final class CatalogStoreReadingTests: XCTestCase {
  private typealias Build = ManifestBuilder

  private func make(
    online: Bool = true, saved: Data? = nil, holding: Data? = nil
  ) throws -> (StoreHarness, ReadingProbe) {
    let probe = ReadingProbe(holding: holding)
    let harness = try StoreHarness(online: online, reading: probe.reading, test: self)
    if let saved { try harness.save(saved) }
    addTeardownBlock {
      probe.release()
      XCTAssertFalse(probe.timedOut)
    }
    return (harness, probe)
  }

  func testTheSavedCopyIsReadOffTheMainThread() async throws {
    let (harness, probe) = try make(saved: Build.listing(["saved"]))
    harness.fetcher.reply(.hang)
    harness.store.start()
    let ok = await harness.waitForSleepers(2)
    XCTAssertTrue(ok)
    XCTAssertEqual(probe.ranOnMainThread, [false])
  }

  func testARefreshIsReadOffTheMainThread() async throws {
    let (harness, probe) = try make()
    let data = Build.listing(["a"])
    harness.serve(data)
    harness.store.start()
    let ok = try await harness.waitForState(.ready(harness.catalog(data), .fresh))
    XCTAssertTrue(ok)
    XCTAssertEqual(probe.ranOnMainThread, [false])
  }

  func testAReadThatWasCancelledChangesNothing() async throws {
    let first = Build.listing(["a"])
    let second = Build.listing(["a", "b"], live: ["b"])
    let (harness, probe) = try make(holding: second)
    harness.serve(first)
    harness.store.start()
    var ok = try await harness.waitForState(.ready(harness.catalog(first), .fresh))
    XCTAssertTrue(ok)
    ok = await harness.waitForSleepers(1)
    XCTAssertTrue(ok)
    harness.serve(second, serverDate: Build.date("2026-12-23T19:00:00Z"))
    await harness.time.advance(by: 60)
    ok = await waitUntil { probe.isHolding }
    XCTAssertTrue(ok)
    harness.reachability.set(isOnline: false)
    ok = try await harness.waitForState(.noConnection(harness.catalog(first)))
    XCTAssertTrue(ok)
    probe.release()
    ok = await waitUntil { !probe.isHolding }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.store.state, try .noConnection(harness.catalog(first)))
    XCTAssertEqual(try Data(contentsOf: harness.savedFile), first)
    XCTAssertEqual(harness.corrected.offsetSeconds, 0)
    XCTAssertTrue(harness.events.isEmpty)
  }

  func testTheSavedCopyStillShowsThreeSecondsAfterStartWhateverTheReadTook() async throws {
    let saved = Build.listing(["saved"])
    let (harness, probe) = try make(saved: saved, holding: saved)
    harness.fetcher.reply(.hang)
    harness.store.start()
    var ok = await waitUntil { probe.isHolding }
    XCTAssertTrue(ok)
    await harness.time.advance(by: 2)
    probe.release()
    ok = await harness.waitForSleepers(2)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 0.9)
    XCTAssertEqual(harness.store.state, .waiting)
    await harness.time.advance(by: 0.1)
    ok = try await harness.waitForState(.ready(harness.catalog(saved), .saved))
    XCTAssertTrue(ok)
  }

  func testTheFirstRequestDoesNotWaitForTheSavedCopy() async throws {
    let saved = Build.listing(["saved"])
    let (harness, probe) = try make(saved: saved, holding: saved)
    harness.fetcher.reply(.hang)
    harness.store.start()
    let ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    XCTAssertTrue(probe.isHolding)
  }

  func testARequestThatFailsBeforeTheSavedCopyIsReadWaitsForItThenFallsBack() async throws {
    let saved = Build.listing(["saved"])
    let (harness, probe) = try make(saved: saved, holding: saved)
    harness.fetcher.reply(.failure(URLError(.cannotConnectToHost)))
    harness.store.start()
    var ok = await harness.waitForRequests(1)
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.store.state, .waiting)
    probe.release()
    ok = try await harness.waitForState(.ready(harness.catalog(saved), .saved))
    XCTAssertTrue(ok)
  }

  func testStartingOfflineStaysWaitingUntilTheReadEndsThenShowsTheCopy() async throws {
    let saved = Build.listing(["saved"])
    let (harness, probe) = try make(online: false, saved: saved, holding: saved)
    harness.store.start()
    var ok = await waitUntil { probe.isHolding }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.store.state, .waiting)
    probe.release()
    ok = try await harness.waitForState(.noConnection(harness.catalog(saved)))
    XCTAssertTrue(ok)
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
  }

  func testAFreshCatalogThatArrivesFirstIsNeverReplacedByALateSavedCopy() async throws {
    let saved = Build.listing(["saved"])
    let fresh = Build.listing(["fresh"])
    let (harness, probe) = try make(saved: saved, holding: saved)
    harness.serve(fresh)
    harness.store.start()
    let current = try harness.catalog(fresh)
    var ok = await harness.waitForState(.ready(current, .fresh))
    XCTAssertTrue(ok)
    XCTAssertTrue(probe.isHolding)
    probe.release()
    ok = await waitUntil { !probe.isHolding }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.store.state, .ready(current, .fresh))
    XCTAssertEqual(harness.time.pendingSleepers, 1)
    harness.reachability.set(isOnline: false)
    ok = await harness.waitForState(.noConnection(current))
    XCTAssertTrue(ok)
  }

  func testStoppingCancelsTheReadAndNothingIsPublishedAfterwards() async throws {
    let saved = Build.listing(["saved"])
    let (harness, probe) = try make(saved: saved, holding: saved)
    harness.fetcher.reply(.hang)
    harness.store.start()
    var ok = await waitUntil { probe.isHolding }
    XCTAssertTrue(ok)
    harness.store.stop()
    probe.release()
    ok = await waitUntil { !probe.isHolding }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(harness.store.state, .waiting)
    ok = await harness.waitForSleepers(0)
    XCTAssertTrue(ok)
  }
}
