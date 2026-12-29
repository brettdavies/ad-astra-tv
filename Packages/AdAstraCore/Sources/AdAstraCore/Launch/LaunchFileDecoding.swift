import Foundation

extension LaunchFile {
  public static func decode(_ data: Data) throws -> LaunchFile {
    let raw = try LaunchWire.decode(RawLaunchFile.self, from: data)
    guard CatalogDecoder.isValidID(raw.id) else { throw CatalogError.missingField("id") }
    guard let status = LaunchStatus(rawValue: raw.status) else { throw CatalogError.missingField("status") }
    let precision = raw.plannedPrecision.flatMap(PlannedPrecision.init(rawValue:))
    let hasPlan = raw.plannedLiftoffAt != nil && precision != nil
    let file = LaunchFile(
      id: raw.id, generatedAt: raw.generatedAt,
      refreshSeconds: min(max(raw.refreshSeconds, refreshRange.lowerBound), refreshRange.upperBound),
      status: status, plannedLiftoffAt: hasPlan ? raw.plannedLiftoffAt : nil,
      plannedPrecision: hasPlan ? precision : nil, liftoffAt: raw.liftoffAt, clockCheckedAt: raw.clockCheckedAt,
      events: Array(sorted((raw.events ?? []).compactMap { $0.value.flatMap { event($0, status: status, liftoff: raw.liftoffAt) } }, by: \.at).prefix(LaunchWire.maxEvents)),
      liftoffExactAt: status == .liftedOff ? exactTime(raw.liftoffExactAt?.value, near: raw.liftoffAt) : nil,
      isLiftoffSignedOff: raw.liftoffAtSignedOff?.value == true,
      mission: (raw.mission?.value).map(MissionDetails.init)
    )
    if let missing = file.missingField { throw CatalogError.missingField(missing) }
    return file
  }

  private var missingField: String? {
    switch status {
    case .scheduled: plannedLiftoffAt == nil ? "plannedLiftoffAt" : (clockCheckedAt == nil ? "clockCheckedAt" : nil)
    case .holding: clockCheckedAt == nil ? "clockCheckedAt" : nil
    case .liftedOff: liftoffAt == nil ? "liftoffAt" : nil
    case .scrubbed: nil
    }
  }

  private static func exactTime(_ string: String?, near liftoff: Date?) -> Date? {
    guard let string, let liftoff,
          let parts = string.wholeMatch(of: /([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2})\.([0-9]{1,3})Z/),
          let whole = try? Date("\(parts.1)Z", strategy: .iso8601), let decimals = Double("0.\(parts.2)")
    else { return nil }
    let date = whole.addingTimeInterval(decimals)
    return abs(date.timeIntervalSince(liftoff)) < LaunchWire.exactTimeReach ? date : nil
  }

  private static func event(_ raw: RawEvent, status: LaunchStatus, liftoff: Date?) -> LaunchEvent? {
    let before = raw.clipBefore ?? LaunchEvent.defaultClipBefore
    let after = raw.clipAfter ?? LaunchEvent.defaultClipAfter
    guard LaunchWire.eventTimes.contains(raw.at), LaunchWire.isValidTitle(raw.title),
          LaunchWire.clipBefore.contains(before), LaunchWire.clipAfter.contains(after)
    else { return nil }
    let isLanding = raw.kind == .landCatch
    let known = isLanding ? raw.outcome?.value.flatMap(EventOutcome.init(rawValue:)) : nil
    let confirmed = isLanding && raw.confirmed == true
    let planned = liftoff?.addingTimeInterval(Double(raw.at))
    return LaunchEvent(
      kind: raw.kind, title: raw.title, at: raw.at, isConfirmed: confirmed && known == nil,
      clipBefore: before, clipAfter: after, outcome: confirmed ? nil : known,
      exactAt: status == .liftedOff ? exactTime(raw.exactAt?.value, near: planned) : nil,
      isSignedOff: raw.atSignedOff?.value == true
    )
  }
}

public extension MomentsFile {
  static func decode(_ data: Data) throws -> MomentsFile {
    let raw = try LaunchWire.decode(RawMoments.self, from: data)
    guard CatalogDecoder.isValidID(raw.videoId) else { throw CatalogError.missingField("videoId") }
    let entries = raw.moments.compactMap(\.value).filter {
      LaunchWire.momentTimes.contains($0.at) && LaunchWire.isValidTitle($0.title)
    }
    let ordered = sorted(entries.map { Entry(title: $0.title, at: $0.at) }, by: \.at)
    return MomentsFile(videoID: raw.videoId, entries: Array(ordered.prefix(LaunchWire.maxMoments)))
  }
}

private func sorted<Item>(_ items: [Item], by key: KeyPath<Item, Int>) -> [Item] {
  items.enumerated().sorted { ($0.element[keyPath: key], $0.offset) < ($1.element[keyPath: key], $1.offset) }
    .map(\.element)
}

enum LaunchWire {
  static let eventTimes = 1 ... 2_592_000
  static let momentTimes = 0 ... 2_592_000
  static let clipBefore = 0 ... 300
  static let clipAfter = 5 ... 600
  static let maxBytes = 50000
  static let maxEvents = 20
  static let maxMoments = 40
  static let maxTitleScalars = 32
  static let exactTimeReach: Double = 1

  private static let directionControls = Set<Unicode.Scalar>(
    [0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069]
      .compactMap(Unicode.Scalar.init)
  )

  static func decode<File: Decodable>(_ type: File.Type, from data: Data) throws -> File {
    guard data.count <= maxBytes else { throw CatalogError.tooLarge }
    guard (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { throw CatalogError.notJSON }
    let decoder = JSONDecoder()
    guard (try? decoder.decode(RawVersion.self, from: data))?.schemaVersion == CatalogDecoder.supportedVersion else {
      throw CatalogError.unsupportedVersion
    }
    decoder.dateDecodingStrategy = .custom(CatalogDecoder.decodeTime)
    do {
      return try decoder.decode(type, from: data)
    } catch let error as DecodingError {
      throw CatalogError.missingField(fieldName(of: error))
    }
  }

  static func isValidTitle(_ title: String) -> Bool {
    !title.isEmpty && title == title.trimmingCharacters(in: .whitespacesAndNewlines)
      && title.unicodeScalars.count <= maxTitleScalars
      && !title.unicodeScalars.contains { $0.properties.generalCategory == .control || directionControls.contains($0) }
  }

  private static func fieldName(of error: DecodingError) -> String {
    switch error {
    case let .keyNotFound(key, _): key.stringValue
    case let .typeMismatch(_, context), let .valueNotFound(_, context), let .dataCorrupted(context):
      context.codingPath.first?.stringValue ?? "file"
    @unknown default: "file"
    }
  }
}

private struct RawLaunchFile: Decodable {
  let id: String
  let generatedAt: Date
  let refreshSeconds: Int
  let status: String
  let plannedLiftoffAt: Date?
  let plannedPrecision: String?
  let liftoffAt: Date?
  let liftoffExactAt: Lossy<String>?
  let liftoffAtSignedOff: Lossy<Bool>?
  let clockCheckedAt: Date?
  let events: [Lossy<RawEvent>]?
  let mission: Lossy<RawMission>?
}

private struct RawEvent: Decodable {
  let kind: EventKind
  let title: String
  let at: Int
  let confirmed: Bool?
  let outcome: Lossy<String>?
  let clipBefore: Int?
  let clipAfter: Int?
  let exactAt: Lossy<String>?
  let atSignedOff: Lossy<Bool>?
}

private struct RawMoments: Decodable {
  struct Entry: Decodable {
    let title: String
    let at: Int
  }

  let videoId: String
  let moments: [Lossy<Entry>]
}
