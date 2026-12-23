import Foundation

public enum CatalogLocationError: Error, Equatable {
  case invalidAddress(String)
}

public struct CatalogLocation: Sendable, Equatable {
  public static let infoKey = "CATALOG_URL"
  public static let sampleManifestURL = URL(string: "https://catalog.example/v1/catalog.json")!

  private static let sampleHost = "catalog.example"
  private static let samplePrefix = ["v1"]

  public let manifestURL: URL
  public let isBundledSample: Bool

  public init(address: String?) throws {
    let trimmed = address?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if trimmed.isEmpty {
      manifestURL = Self.sampleManifestURL
      isBundledSample = true
      return
    }
    guard let url = URL(string: trimmed, encodingInvalidCharacters: false),
          ["http", "https"].contains(url.scheme?.lowercased()), url.host?.isEmpty == false
    else {
      throw CatalogLocationError.invalidAddress(trimmed)
    }
    manifestURL = url
    isBundledSample = false
  }

  public init(bundle: Bundle) throws {
    let value = bundle.object(forInfoDictionaryKey: Self.infoKey)
    if let value, !(value is String) {
      throw CatalogLocationError.invalidAddress(String(describing: value))
    }
    try self.init(address: value as? String)
  }

  public func streamHosts(isDebug: Bool) -> StreamHosts {
    StreamHosts(catalogURL: manifestURL, isDebug: isDebug, allowsSampleStreams: isBundledSample)
  }

  public func resolve(_ url: URL) -> URL {
    guard isBundledSample, url.host?.lowercased() == Self.sampleHost,
          url.scheme?.lowercased() == "https", url.user == nil,
          let root = Bundle.module.url(forResource: "Sample", withExtension: nil)
    else { return url }
    let parts = url.pathComponents.filter { $0 != "/" }
    guard parts.starts(with: Self.samplePrefix), parts.count > Self.samplePrefix.count,
          !parts.contains(where: { $0 == "." || $0 == ".." || $0.contains("/") })
    else { return url }
    let file = parts.dropFirst(Self.samplePrefix.count).reduce(root) { $0.appending(path: $1) }.standardizedFileURL
    guard file.path.hasPrefix(root.standardizedFileURL.path + "/") else { return url }
    return file
  }
}
