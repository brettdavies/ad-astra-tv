import Foundation

final class StubURLProtocol: URLProtocol, @unchecked Sendable {
  enum Route {
    case body(Data)
    case redirect(to: URL)
  }

  private static let lock = NSLock()
  nonisolated(unsafe) private static var routes: [URL: Route] = [:]
  nonisolated(unsafe) private static var log: [URL] = []

  static func serve(_ routes: [URL: Route]) {
    lock.withLock {
      self.routes = routes
      log = []
    }
  }

  static var requested: [URL] {
    lock.withLock { log }
  }

  override class func canInit(with request: URLRequest) -> Bool { true }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url else { return }
    let route = Self.lock.withLock { () -> Route? in
      Self.log.append(url)
      return Self.routes[url]
    }
    switch route {
    case .redirect(let target):
      let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": target.absoluteString])!
      client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocolDidFinishLoading(self)
    case .body(let data):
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
