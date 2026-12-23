import Foundation

final class StubURLProtocol: URLProtocol, @unchecked Sendable {
  enum Route {
    case body(Data)
    case redirect(to: URL)
  }

  private static let lock = NSLock()
  private nonisolated(unsafe) static var routes: [URL: Route] = [:]
  private nonisolated(unsafe) static var log: [URL] = []

  static func serve(_ routes: [URL: Route]) {
    lock.withLock {
      self.routes = routes
      log = []
    }
  }

  static var requested: [URL] {
    lock.withLock { log }
  }

  override static func canInit(with request: URLRequest) -> Bool { true }

  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url else { return }
    let route = Self.lock.withLock { () -> Route? in
      Self.log.append(url)
      return Self.routes[url]
    }
    switch route {
    case let .redirect(target):
      let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": target.absoluteString])!
      client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocolDidFinishLoading(self)
    case let .body(data):
      let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    case nil:
      client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
    }
  }

  override func stopLoading() {}
}
