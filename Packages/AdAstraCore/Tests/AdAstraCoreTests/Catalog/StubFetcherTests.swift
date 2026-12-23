@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

final class StubFetcherTests: XCTestCase {
  private let url = URL(string: "https://example.com/a.json")!

  func testRepliesByURLThenByDefault() async throws {
    let stub = StubFetcher()
    stub.reply(.file(Data("one".utf8)))
    stub.reply(.file(Data("two".utf8), serverDate: Date(timeIntervalSince1970: 5)), for: url)
    let special = try await stub.fetch(url)
    let other = try await stub.fetch(XCTUnwrap(URL(string: "https://example.com/b.json")))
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
    let url = url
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
