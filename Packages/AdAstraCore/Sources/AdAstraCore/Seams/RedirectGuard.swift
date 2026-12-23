import Foundation

final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
  static func allows(from: URL, to: URL) -> Bool {
    guard let scheme = from.scheme?.lowercased(), scheme == to.scheme?.lowercased(),
          let host = from.host(percentEncoded: true)?.lowercased(),
          host == to.host(percentEncoded: true)?.lowercased()
    else { return false }
    let ports = ["https": 443, "http": 80]
    return (from.port ?? ports[scheme]) == (to.port ?? ports[scheme])
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    guard let from = response.url, let to = request.url, Self.allows(from: from, to: to) else {
      completionHandler(nil)
      return
    }
    completionHandler(request)
  }
}
