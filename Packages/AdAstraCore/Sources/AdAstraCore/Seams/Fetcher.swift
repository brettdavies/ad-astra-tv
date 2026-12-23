import Foundation

public struct FetchedFile: Sendable, Equatable {
  public let data: Data
  public let serverDate: Date?

  public init(data: Data, serverDate: Date? = nil) {
    self.data = data
    self.serverDate = serverDate
  }
}

public enum FetchError: Error, Equatable {
  case badStatus(Int)
  case tooLarge
}

public protocol Fetcher: Sendable {
  func fetch(_ url: URL) async throws -> FetchedFile
}

public struct URLSessionFetcher: Fetcher {
  public static let timeoutSeconds: Double = 10

  public let maxBytes: Int
  private let session: URLSession

  public init(maxBytes: Int = CatalogDecoder.maxBytes) {
    self.init(maxBytes: maxBytes, protocolClasses: [])
  }

  init(maxBytes: Int, protocolClasses: [AnyClass]) {
    self.maxBytes = maxBytes
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = protocolClasses + (configuration.protocolClasses ?? [])
    configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
    configuration.urlCache = nil
    configuration.timeoutIntervalForRequest = Self.timeoutSeconds
    configuration.timeoutIntervalForResource = Self.timeoutSeconds
    session = URLSession(configuration: configuration)
  }

  public func fetch(_ url: URL) async throws -> FetchedFile {
    let (bytes, response) = try await session.bytes(from: url, delegate: RedirectGuard())
    var data = Data()
    for try await byte in bytes {
      data.append(byte)
      if data.count > maxBytes { throw FetchError.tooLarge }
    }
    return try Self.file(data: data, response: response)
  }

  static func file(data: Data, response: URLResponse) throws -> FetchedFile {
    guard let http = response as? HTTPURLResponse else {
      return FetchedFile(data: data)
    }
    guard (200 ..< 300).contains(http.statusCode) else {
      throw FetchError.badStatus(http.statusCode)
    }
    let serverDate = http.value(forHTTPHeaderField: "Date").flatMap { try? Date($0, strategy: .http) }
    return FetchedFile(data: data, serverDate: serverDate)
  }
}
