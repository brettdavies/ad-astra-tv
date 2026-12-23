import Foundation

public struct StreamHosts: Sendable {
  public static let broadcastHosts = ["video.pscp.tv", "video.twimg.com"]
  public static let sampleStreamHost = "devstreaming-cdn.apple.com"

  private let catalogHost: String?
  private let catalogPort: Int?
  private let streamHosts: [String]
  private let opensLocalHTTP: Bool

  public init(catalogURL: URL, isDebug: Bool, allowsSampleStreams: Bool) {
    catalogHost = Self.plainHost(of: catalogURL)
    catalogPort = Self.effectivePort(of: catalogURL)
    streamHosts = Self.broadcastHosts + (allowsSampleStreams ? [Self.sampleStreamHost] : [])
    opensLocalHTTP = isDebug && catalogURL.scheme?.lowercased() == "http"
  }

  public func allowsStream(_ url: URL) -> Bool {
    if allowsLocal(url) { return true }
    guard url.scheme?.lowercased() == "https", Self.effectivePort(of: url) == 443,
          let host = Self.plainHost(of: url)
    else { return false }
    return streamHosts.contains { host == $0 || host.hasSuffix("." + $0) }
  }

  public func allowsCatalogFile(_ url: URL) -> Bool {
    if allowsLocal(url) { return true }
    return url.scheme?.lowercased() == "https" && isCatalogOrigin(url)
  }

  private func allowsLocal(_ url: URL) -> Bool {
    guard opensLocalHTTP, let scheme = url.scheme?.lowercased() else { return false }
    return ["http", "https"].contains(scheme) && isCatalogOrigin(url)
  }

  private func isCatalogOrigin(_ url: URL) -> Bool {
    guard let catalogHost, Self.plainHost(of: url) == catalogHost else { return false }
    return Self.effectivePort(of: url) == catalogPort
  }

  private static func effectivePort(of url: URL) -> Int? {
    url.port ?? ["https": 443, "http": 80][url.scheme?.lowercased() ?? ""]
  }

  private static func plainHost(of url: URL) -> String? {
    guard url.user == nil, url.password == nil,
          let host = url.host(percentEncoded: true)?.lowercased(), !host.isEmpty,
          host.utf8.allSatisfy({ ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) || $0 == 45 || $0 == 46 })
    else { return nil }
    return host
  }
}
