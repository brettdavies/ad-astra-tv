@testable import AdAstraTV
import os
import UIKit
import XCTest

@MainActor
final class ImageStoreTests: XCTestCase {
  func testStoredPictureWithExpiredCacheTimeStillLoadsOffline() async throws {
    let store = try makeStore()
    let url = try XCTUnwrap(URL(string: "https://pictures.invalid/expired.png"))
    try save(
      png(.blue),
      headers: ["Cache-Control": "max-age=60", "Date": "Mon, 01 Jan 2024 00:00:00 GMT"],
      at: url,
      in: store.cache
    )
    store.isOffline = true

    let image = await store.image(at: url, maxPixelSize: 64)

    XCTAssertNotNil(image)
  }

  func testTintIsAVeryDarkToneOfThePicture() async throws {
    let store = try makeStore()
    let file = FileManager.default.temporaryDirectory.appending(path: "tint-\(UUID().uuidString).png")
    try png(UIColor(red: 0.2, green: 0.5, blue: 1, alpha: 1)).write(to: file)
    addTeardownBlock { try? FileManager.default.removeItem(at: file) }

    let tint = await store.tint(at: file)

    XCTAssertLessThanOrEqual(max(tint.red, tint.green, tint.blue), 0.1)
    XCTAssertGreaterThan(tint.blue, tint.red)
  }

  func testOfflineSendsNoRequestAndTintWithoutAPictureIsNearBlack() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    StubPictures.reset([StubPictures.Reply(status: 200, body: png(.blue))])
    store.isOffline = true
    let url = try XCTUnwrap(URL(string: "https://pictures.invalid/none.png"))

    let tint = await store.tint(at: url)

    XCTAssertEqual(tint, .fallback)
    XCTAssertEqual(StubPictures.served, 0, "a request was sent while offline")
  }

  func testPictureLoadsAfterAnErrorAnswerWasCached() async throws {
    let store = try makeStore(protocolClasses: [StubPictures.self])
    let url = try XCTUnwrap(URL(string: "https://pictures.invalid/recovers.png"))
    let error = StubPictures.Reply(status: 404, body: Data("missing".utf8))
    StubPictures.reset([error, error, StubPictures.Reply(status: 200, body: png(.blue))])

    let whileDown = await store.image(at: url, maxPixelSize: 64)

    XCTAssertNil(whileDown)
    XCTAssertEqual(StubPictures.served, 2, "a refused answer should be asked for once more, bypassing the cache")

    let afterRecovery = await store.image(at: url, maxPixelSize: 64)

    XCTAssertNotNil(afterRecovery)
  }

  private func makeStore(protocolClasses: [AnyClass] = []) throws -> ImageStore {
    let directory = FileManager.default.temporaryDirectory
      .appending(path: "image-store-\(UUID().uuidString)", directoryHint: .isDirectory)
    addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
    return ImageStore(cacheDirectory: directory, protocolClasses: protocolClasses)
  }

  private func png(_ color: UIColor) -> Data {
    let size = CGSize(width: 64, height: 64)
    return UIGraphicsImageRenderer(size: size).pngData { context in
      color.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
  }

  private func save(_ data: Data, headers: [String: String], at url: URL, in cache: URLCache) throws {
    let response = try XCTUnwrap(
      HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)
    )
    cache.storeCachedResponse(CachedURLResponse(response: response, data: data), for: URLRequest(url: url))
  }
}

private final class StubPictures: URLProtocol {
  struct Reply: Sendable {
    let status: Int
    let body: Data
  }

  private struct State: Sendable {
    var replies: [Reply] = []
    var served = 0
  }

  private static let state = OSAllocatedUnfairLock(initialState: State())

  static var served: Int { state.withLock { $0.served } }

  static func reset(_ replies: [Reply]) {
    state.withLock { $0 = State(replies: replies) }
  }

  override static func canInit(with request: URLRequest) -> Bool { true }

  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    if request.cachePolicy == .returnCacheDataDontLoad {
      client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
      return
    }
    let reply = Self.state.withLock { state -> Reply? in
      guard !state.replies.isEmpty else { return nil }
      state.served += 1
      return state.replies.removeFirst()
    }
    guard let reply, let url = request.url,
          let response = HTTPURLResponse(
            url: url,
            statusCode: reply.status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Cache-Control": "max-age=86400"]
          )
    else {
      client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
      return
    }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
    client?.urlProtocol(self, didLoad: reply.body)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
