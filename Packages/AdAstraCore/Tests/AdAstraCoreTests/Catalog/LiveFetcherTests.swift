@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

final class LiveFetcherTests: XCTestCase {
  private let url = URL(string: "https://example.com/a.json")!

  private func response(_ status: Int, date: String? = nil) -> HTTPURLResponse {
    HTTPURLResponse(
      url: url, statusCode: status, httpVersion: nil, headerFields: date.map { ["Date": $0] }
    )!
  }

  func testTheDateHeaderBecomesTheServerDate() throws {
    let file = try URLSessionFetcher.file(
      data: Data("x".utf8), response: response(200, date: "Wed, 23 Dec 2026 20:00:00 GMT")
    )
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

  func testABodyOverTheLimitIsRefusedAndOneAtTheLimitIsKept() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "fetch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    let exact = folder.appending(path: "exact.json")
    let over = folder.appending(path: "over.json")
    try Data(repeating: 0x20, count: 10).write(to: exact)
    try Data(repeating: 0x20, count: 11).write(to: over)
    let fetcher = URLSessionFetcher(maxBytes: 10)
    let kept = try await fetcher.fetch(exact)
    XCTAssertEqual(kept.data.count, 10)
    do {
      _ = try await fetcher.fetch(over)
      XCTFail("expected the body to be refused")
    } catch {
      XCTAssertEqual(error as? FetchError, .tooLarge)
    }
  }

  func testTheDefaultLimitIsTheLargestFileTheContractAllows() {
    XCTAssertEqual(URLSessionFetcher().maxBytes, CatalogDecoder.maxBytes)
  }

  func testRedirectsStayOnTheSameSchemeHostAndPort() {
    func allows(_ from: String, _ to: String) -> Bool {
      RedirectGuard.allows(from: URL(string: from)!, to: URL(string: to)!)
    }
    let origin = "https://data.example.org/v1/catalog.json"
    XCTAssertTrue(allows(origin, "https://DATA.example.org/v1/other.json"))
    XCTAssertTrue(allows(origin, "https://data.example.org:443/v1/other.json"))
    XCTAssertFalse(allows(origin, "https://other.example.org/v1/catalog.json"))
    XCTAssertFalse(allows(origin, "http://data.example.org/v1/catalog.json"))
    XCTAssertFalse(allows(origin, "https://data.example.org:8443/v1/catalog.json"))
    XCTAssertFalse(allows(origin, "https://data.example.org.evil.test/v1/catalog.json"))
    XCTAssertFalse(allows(origin, "file:///etc/hosts"))
  }

  func testTheSessionRefusesARedirectToAnotherOriginAndFollowsOneWithinTheOrigin() async throws {
    let origin = try XCTUnwrap(URL(string: "https://data.example.org/v1/catalog.json"))
    let same = try XCTUnwrap(URL(string: "https://data.example.org/v1/moved.json"))
    let other = try XCTUnwrap(URL(string: "https://other.example.org/v1/catalog.json"))
    let away = try XCTUnwrap(URL(string: "https://data.example.org/v1/away.json"))
    StubURLProtocol.serve([
      origin: .redirect(to: same), same: .body(Data("ok".utf8)),
      away: .redirect(to: other), other: .body(Data("elsewhere".utf8)),
    ])
    let fetcher = URLSessionFetcher(maxBytes: 100, protocolClasses: [StubURLProtocol.self])
    let followed = try await fetcher.fetch(origin)
    XCTAssertEqual(followed.data, Data("ok".utf8))
    do {
      _ = try await fetcher.fetch(away)
      XCTFail("expected the redirect to be refused")
    } catch {
      XCTAssertEqual(error as? FetchError, .badStatus(302))
    }
    XCTAssertFalse(StubURLProtocol.requested.contains(other))
  }
}
