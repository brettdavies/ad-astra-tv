import AdAstraTestSupport
import XCTest

@testable import AdAstraCore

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
