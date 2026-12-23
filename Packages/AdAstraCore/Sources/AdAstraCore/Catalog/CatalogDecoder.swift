import Foundation

public enum CatalogError: Error, Equatable {
  case notJSON
  case missingField(String)
  case unsupportedVersion
  case tooLarge
}

public struct CatalogDecoder: Sendable {
  public static let supportedVersion = 1
  public static let maxBytes = 1_000_000
  public static let maxVideos = 500
  public static let maxLaunches = 200
  public static let maxDurationSeconds = 2_592_000

  private let hosts: StreamHosts

  public init(hosts: StreamHosts) {
    self.hosts = hosts
  }

  public func decode(_ data: Data) throws -> Catalog {
    guard data.count <= Self.maxBytes else { throw CatalogError.tooLarge }
    guard (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else {
      throw CatalogError.notJSON
    }
    let decoder = JSONDecoder()
    guard (try? decoder.decode(RawVersion.self, from: data))?.schemaVersion == Self.supportedVersion else {
      throw CatalogError.unsupportedVersion
    }
    decoder.dateDecodingStrategy = .custom(Self.decodeTime)
    let raw: RawCatalog
    do {
      raw = try decoder.decode(RawCatalog.self, from: data)
    } catch let error as DecodingError {
      throw CatalogError.missingField(Self.fieldName(of: error))
    }
    return Catalog(
      generatedAt: raw.generatedAt,
      refreshSeconds: raw.refreshSeconds,
      videos: firstOfEachID(raw.videos.prefix(Self.maxVideos).compactMap { $0.value.flatMap(video) }),
      launches: firstOfEachID(raw.launches.prefix(Self.maxLaunches).compactMap { $0.value.flatMap(launch) })
    )
  }

  private func video(_ raw: RawVideo) -> Video? {
    guard Self.isValidID(raw.id), let kind = VideoKind(rawValue: raw.kind) else { return nil }
    var state: BroadcastState?
    if kind == .broadcast {
      guard let known = raw.state.flatMap(BroadcastState.init(rawValue:)) else { return nil }
      state = known
    }
    var streamURL: URL?
    if let address = raw.streamUrl {
      guard let url = Self.url(address, allowedBy: hosts.allowsStream) else { return nil }
      streamURL = url
    } else if kind == .postedVideo || state == .live {
      return nil
    }
    return Video(
      id: raw.id,
      kind: kind,
      title: raw.title,
      shortTitle: raw.shortTitle,
      description: raw.description,
      date: raw.date,
      state: state,
      streamURL: streamURL,
      durationSeconds: raw.durationSeconds.flatMap { (1...Self.maxDurationSeconds).contains($0) ? $0 : nil },
      launchID: raw.launchId.flatMap { Self.isValidID($0) ? $0 : nil },
      images: VideoImages(
        wide: Self.url(raw.images?.wide, allowedBy: hosts.allowsCatalogFile),
        small: Self.url(raw.images?.small, allowedBy: hosts.allowsCatalogFile)
      ),
      momentsURL: Self.url(raw.momentsUrl, allowedBy: hosts.allowsCatalogFile),
      captionedStreamURL: streamURL == nil
        ? nil : Self.url(raw.captionedStreamUrl, allowedBy: hosts.allowsCatalogFile)
    )
  }

  private func launch(_ raw: RawLaunch) -> LaunchEntry? {
    guard Self.isValidID(raw.id) else { return nil }
    let precision = raw.plannedPrecision.flatMap(PlannedPrecision.init(rawValue:))
    let hasPlan = raw.plannedLiftoffAt != nil && precision != nil
    return LaunchEntry(
      id: raw.id,
      title: raw.title,
      shortTitle: raw.shortTitle,
      url: Self.url(raw.url, allowedBy: hosts.allowsCatalogFile),
      plannedLiftoffAt: hasPlan ? raw.plannedLiftoffAt : nil,
      plannedPrecision: hasPlan ? precision : nil
    )
  }

  private func firstOfEachID<Item: Identifiable>(_ items: [Item]) -> [Item] where Item.ID == String {
    var seen = Set<String>()
    return items.filter { seen.insert($0.id).inserted }
  }

  private static func url(_ string: String?, allowedBy allows: (URL) -> Bool) -> URL? {
    guard let string, string.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
      let url = URL(string: string, encodingInvalidCharacters: false), allows(url)
    else { return nil }
    return url
  }

  static func isValidID(_ id: String) -> Bool {
    (1...64).contains(id.utf8.count)
      && id.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) || $0 == 45 || $0 == 95 }
  }

  static func decodeTime(_ decoder: any Decoder) throws -> Date {
    let string = try decoder.singleValueContainer().decode(String.self)
    guard string.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z/) != nil,
      let date = try? Date(string, strategy: .iso8601)
    else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Not a UTC time in whole seconds"))
    }
    return date
  }

  private static func fieldName(of error: DecodingError) -> String {
    if case .keyNotFound(let key, _) = error { return key.stringValue }
    switch error {
    case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context),
      .keyNotFound(_, let context):
      return context.codingPath.first?.stringValue ?? "catalog"
    @unknown default:
      return "catalog"
    }
  }
}

private struct RawVersion: Decodable {
  let schemaVersion: Int
}

struct Lossy<Value: Decodable>: Decodable {
  let value: Value?

  init(from decoder: any Decoder) {
    value = try? decoder.singleValueContainer().decode(Value.self)
  }
}

private struct RawCatalog: Decodable {
  let generatedAt: Date
  let refreshSeconds: Int
  let videos: [Lossy<RawVideo>]
  let launches: [Lossy<RawLaunch>]
}

private struct RawVideo: Decodable {
  struct Images: Decodable {
    let wide: String?
    let small: String?
  }

  let id: String
  let kind: String
  let title: String
  let shortTitle: String?
  let description: String
  let date: Date
  let state: String?
  let streamUrl: String?
  let durationSeconds: Int?
  let launchId: String?
  let images: Images?
  let momentsUrl: String?
  let captionedStreamUrl: String?
}

private struct RawLaunch: Decodable {
  let id: String
  let title: String
  let shortTitle: String?
  let url: String?
  let plannedLiftoffAt: Date?
  let plannedPrecision: String?
}
