import Foundation

public struct StreamHosts: Sendable {
  public static let broadcastHosts = ["video.pscp.tv", "video.twimg.com"]
  public static let sampleStreamHost = "devstreaming-cdn.apple.com"

  private let catalogHost: String?
  private let streamHosts: [String]
  private let opensLocalHTTP: Bool

  public init(catalogURL: URL, isDebug: Bool, allowsSampleStreams: Bool) {
    catalogHost = catalogURL.host?.lowercased()
    streamHosts = Self.broadcastHosts + (allowsSampleStreams ? [Self.sampleStreamHost] : [])
    opensLocalHTTP = isDebug && catalogURL.scheme?.lowercased() == "http"
  }

  public func allowsStream(_ url: URL) -> Bool {
    if allowsLocal(url) { return true }
    return url.scheme?.lowercased() == "https" && streamHosts.contains { matches(url, host: $0) }
  }

  public func allowsCatalogFile(_ url: URL) -> Bool {
    if allowsLocal(url) { return true }
    guard url.scheme?.lowercased() == "https", let catalogHost else { return false }
    return matches(url, host: catalogHost)
  }

  private func allowsLocal(_ url: URL) -> Bool {
    guard opensLocalHTTP, let catalogHost, let scheme = url.scheme?.lowercased() else { return false }
    return ["http", "https"].contains(scheme) && matches(url, host: catalogHost)
  }

  private func matches(_ url: URL, host allowed: String) -> Bool {
    guard url.user == nil, url.password == nil, let host = url.host?.lowercased() else { return false }
    return host == allowed || host.hasSuffix("." + allowed)
  }
}
