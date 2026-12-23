@testable import AdAstraTV
import os
import UIKit
import XCTest

@MainActor
class ImageStoreTestCase: XCTestCase {
  func makeStore(protocolClasses: [AnyClass] = []) throws -> ImageStore {
    let directory = FileManager.default.temporaryDirectory
      .appending(path: "image-store-\(UUID().uuidString)", directoryHint: .isDirectory)
    addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
    return ImageStore(cacheDirectory: directory, protocolClasses: protocolClasses)
  }

  func png(_ color: UIColor) -> Data {
    let size = CGSize(width: 64, height: 64)
    return UIGraphicsImageRenderer(size: size).pngData { context in
      color.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
  }
}

final class StubPictures: URLProtocol {
  struct Reply: Sendable {
    var status: Int
    var body: Data
    var headers: [String: String] = [:]

    static func redirect(to url: URL) -> Reply {
      Reply(status: 302, body: Data(), headers: ["Location": url.absoluteString])
    }
  }

  private struct State: Sendable {
    var replies: [Reply] = []
    var served = 0
    var requested: [URL] = []
  }

  private static let state = OSAllocatedUnfairLock(initialState: State())

  static var served: Int { state.withLock { $0.served } }

  static var requested: [URL] { state.withLock { $0.requested } }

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
    let requestedURL = request.url
    let reply = Self.state.withLock { state -> Reply? in
      if let requestedURL { state.requested.append(requestedURL) }
      guard !state.replies.isEmpty else { return nil }
      state.served += 1
      return state.replies.removeFirst()
    }
    guard let reply, let url = request.url,
          let response = HTTPURLResponse(
            url: url,
            statusCode: reply.status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Cache-Control": "max-age=86400"].merging(reply.headers) { $1 }
          )
    else {
      client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
      return
    }
    if let location = reply.headers["Location"].flatMap(URL.init(string:)) {
      client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: location), redirectResponse: response)
    }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
    client?.urlProtocol(self, didLoad: reply.body)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
