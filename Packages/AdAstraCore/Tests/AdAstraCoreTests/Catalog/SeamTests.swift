import AdAstraTestSupport
import XCTest

@testable import AdAstraCore

final class CorrectedTimeTests: XCTestCase {
  private let truth = ManifestBuilder.date("2026-12-23T20:00:00Z")

  private func corrected(clockOffBy seconds: Double) -> (CorrectedTime, ManualTime) {
    let manual = ManualTime(now: truth.addingTimeInterval(seconds))
    return (CorrectedTime(base: manual), manual)
  }

  func testAClockFortyFiveSecondsFastIsCorrected() {
    let (time, _) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    XCTAssertEqual(time.now, truth)
    XCTAssertEqual(time.offsetSeconds, -45)
  }

  func testAClockFortyFiveSecondsSlowIsCorrectedAfterBeingFast() {
    let (time, manual) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    manual.set(now: truth.addingTimeInterval(-45))
    time.observe(serverDate: truth)
    XCTAssertEqual(time.now, truth)
  }

  func testACorrectionKeepsTrackAsTimePasses() async {
    let (time, manual) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    await manual.advance(by: 30)
    XCTAssertEqual(time.now, truth.addingTimeInterval(30))
  }

  func testADifferenceUnderTwoSecondsIsIgnored() {
    let (time, _) = corrected(clockOffBy: 1)
    time.observe(serverDate: truth)
    XCTAssertEqual(time.now, truth.addingTimeInterval(1))
    let (edge, _) = corrected(clockOffBy: 1.9)
    edge.observe(serverDate: truth)
    XCTAssertEqual(edge.offsetSeconds, 0)
    let (limit, _) = corrected(clockOffBy: 2)
    limit.observe(serverDate: truth)
    XCTAssertEqual(limit.offsetSeconds, -2)
  }

  func testASmallDifferenceAfterALargeOneClearsTheCorrection() {
    let (time, manual) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    manual.set(now: truth.addingTimeInterval(1))
    time.observe(serverDate: truth)
    XCTAssertEqual(time.offsetSeconds, 0)
  }

  func testSleepingFollowsTheBaseClock() async throws {
    let (time, manual) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    let finished = Locked(false)
    let sleeper = Task {
      try await time.sleep(for: 5)
      finished.set(true)
    }
    while manual.pendingSleepers == 0 { await Task.yield() }
    await manual.advance(by: 4.9)
    XCTAssertFalse(finished.value)
    await manual.advance(by: 0.1)
    try await sleeper.value
    XCTAssertTrue(finished.value)
  }
}

final class ManualTimeTests: XCTestCase {
  func testSleepersWakeInDeadlineOrderAsTimeAdvances() async {
    let time = ManualTime()
    let woke = Locked<[String]>([])
    let long = Task { try? await time.sleep(for: 10); woke.append("long") }
    let short = Task { try? await time.sleep(for: 3); woke.append("short") }
    while time.pendingSleepers < 2 { await Task.yield() }
    await time.advance(by: 2.9)
    XCTAssertEqual(woke.value, [])
    await time.advance(by: 0.1)
    XCTAssertEqual(woke.value, ["short"])
    await time.advance(by: 7)
    await long.value
    await short.value
    XCTAssertEqual(woke.value, ["short", "long"])
  }

  func testCancellingASleeperEndsItWithoutAdvancing() async {
    let time = ManualTime()
    let task = Task { try await time.sleep(for: 100) }
    while time.pendingSleepers == 0 { await Task.yield() }
    task.cancel()
    do {
      try await task.value
      XCTFail("expected cancellation")
    } catch {
      XCTAssertTrue(error is CancellationError)
    }
    XCTAssertEqual(time.pendingSleepers, 0)
  }

  func testSleepingInACancelledTaskEndsAtOnce() async {
    let time = ManualTime()
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      try await time.sleep(for: 100)
    }
    let result = await task.result
    XCTAssertThrowsError(try result.get())
    XCTAssertEqual(time.pendingSleepers, 0)
  }
}

final class StubFetcherTests: XCTestCase {
  private let url = URL(string: "https://example.com/a.json")!

  func testRepliesByURLThenByDefault() async throws {
    let stub = StubFetcher()
    stub.reply(.file(Data("one".utf8)))
    stub.reply(.file(Data("two".utf8), serverDate: Date(timeIntervalSince1970: 5)), for: url)
    let special = try await stub.fetch(url)
    let other = try await stub.fetch(URL(string: "https://example.com/b.json")!)
    XCTAssertEqual(special.data, Data("two".utf8))
    XCTAssertEqual(special.serverDate, Date(timeIntervalSince1970: 5))
    XCTAssertEqual(other.data, Data("one".utf8))
    XCTAssertEqual(stub.requests.count, 2)
  }

  func testAFailureIsThrown() async {
    let stub = StubFetcher()
    stub.reply(.failure(FetchError.badStatus(503)))
    do {
      _ = try await stub.fetch(url)
      XCTFail("expected a failure")
    } catch {
      XCTAssertEqual(error as? FetchError, .badStatus(503))
    }
  }

  func testAHangEndsWhenAnsweredOrCancelled() async throws {
    let stub = StubFetcher()
    stub.reply(.hang)
    let url = self.url
    let answered = Task { try await stub.fetch(url) }
    let cancelled = Task { try await stub.fetch(url) }
    while stub.pendingRequests < 2 { await Task.yield() }
    cancelled.cancel()
    do {
      _ = try await cancelled.value
      XCTFail("expected cancellation")
    } catch {
      XCTAssertTrue(error is CancellationError)
    }
    stub.answer(.file(Data("late".utf8)))
    let file = try await answered.value
    XCTAssertEqual(file.data, Data("late".utf8))
    XCTAssertEqual(stub.pendingRequests, 0)
  }
}

final class LiveFetcherTests: XCTestCase {
  private let url = URL(string: "https://example.com/a.json")!

  private func response(_ status: Int, date: String? = nil) -> HTTPURLResponse {
    HTTPURLResponse(
      url: url, statusCode: status, httpVersion: nil, headerFields: date.map { ["Date": $0] })!
  }

  func testTheDateHeaderBecomesTheServerDate() throws {
    let file = try URLSessionFetcher.file(
      data: Data("x".utf8), response: response(200, date: "Wed, 23 Dec 2026 20:00:00 GMT"))
    XCTAssertEqual(file.serverDate, ManifestBuilder.date("2026-12-23T20:00:00Z"))
    XCTAssertEqual(file.data, Data("x".utf8))
  }

  func testAMissingOrUnreadableDateIsNil() throws {
    XCTAssertNil(try URLSessionFetcher.file(data: Data(), response: response(200)).serverDate)
    XCTAssertNil(try URLSessionFetcher.file(data: Data(), response: response(200, date: "yesterday")).serverDate)
  }

  func testAnErrorStatusIsRefused() {
    for status in [301, 404, 500] {
      XCTAssertThrowsError(try URLSessionFetcher.file(data: Data(), response: response(status))) { error in
        XCTAssertEqual(error as? FetchError, .badStatus(status))
      }
    }
  }

  func testAFileAddressHasNoStatusOrDate() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "fetch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    let path = folder.appending(path: "a.json")
    try Data("{}".utf8).write(to: path)
    let file = try await URLSessionFetcher().fetch(path)
    XCTAssertEqual(file.data, Data("{}".utf8))
    XCTAssertNil(file.serverDate)
  }

  func testTheLiveClockIsTheSystemClock() async throws {
    let before = Date()
    let now = SystemTime().now
    XCTAssertLessThan(abs(now.timeIntervalSince(before)), 5)
    try await SystemTime().sleep(for: 0.001)
  }
}

final class Locked<Value: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: Value

  init(_ value: Value) { stored = value }

  var value: Value { lock.withLock { stored } }

  func set(_ value: Value) { lock.withLock { stored = value } }
}

extension Locked where Value == [String] {
  func append(_ item: String) { lock.withLock { stored.append(item) } }
}
