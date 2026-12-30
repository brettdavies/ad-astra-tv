import Foundation

/// A recording's media playlist with steady dates: one date that follows the segment lengths, counted from a fixed
/// point, so that recordings whose own dates wander can be matched by date.
public struct SteadyPlaylist: Sendable {
  /// The date at 0 on the shared clock. Any date serves, as long as every recording counts from the same one.
  static let sharedStart = 1_767_268_800.0

  private struct Segment: Sendable { let place: Double; let length: Double; let date: Double? }

  private static let dateTag = "#EXT-X-PROGRAM-DATE-TIME:"

  /// The playlist to play; its addresses need no other base.
  public var text = ""
  /// The fixed point's place in the video.
  public let fixedPlace: Double
  private let segments: [Segment]

  /// Nil when the list's dates do not lead to the fixed point.
  public init?(_ original: String, fixedPoint: FixedPoint, base: URL) {
    let lines = original.utf8.split(separator: 0x0A).map { Substring($0.last == 0x0D ? $0.dropLast() : $0) }
    segments = Self.segments(in: lines)
    guard let place = Self.place(of: fixedPoint.date.timeIntervalSince1970, in: segments) else { return nil }
    fixedPlace = place
    text = Self.rewrite(lines, first: Self.sharedStart + fixedPoint.clock - place, base: base)
  }

  /// The recording's own date at a place in the video.
  public func date(at place: Double) -> Date? {
    var low = 0, high = segments.count
    while low < high {
      let middle = (low + high) / 2
      if segments[middle].place <= place { low = middle + 1 } else { high = middle }
    }
    guard low > 0 else { return nil }
    var index = low - 1
    while index > 0, segments[index].date == nil { index -= 1 }
    return segments[index].date.map { Date(timeIntervalSince1970: $0 + place - segments[index].place) }
  }

  private static func length(_ line: Substring) -> Double? {
    guard line.utf8.starts(with: "#EXTINF:".utf8) else { return nil }
    return Double(Substring(line.utf8.dropFirst(8).prefix { $0 != 0x2C })) ?? 0
  }

  private static func segments(in lines: [Substring]) -> [Segment] {
    var found: [Segment] = []
    var place = 0.0
    var date: Double?
    for line in lines {
      if line.utf8.starts(with: dateTag.utf8) { date = seconds(Substring(line.utf8.dropFirst(dateTag.utf8.count))) }
      guard let length = length(line) else { continue }
      found.append(Segment(place: place, length: length, date: date))
      place += length
      date = nil
    }
    return found.map(\.self) // without the spare room that appending left
  }

  /// "2026-12-21T21:13:58.740Z" is read by its digits: Foundation's parser is too slow for the tens of thousands of
  /// dates in a day-long list.
  private static func seconds(_ text: Substring) -> Double? {
    let bytes = Array(text.utf8)
    guard bytes.count >= 20, bytes[bytes.count - 1] == 0x5A else {
      return (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(String(text)))?.timeIntervalSince1970
    }
    func number(_ from: Int, _ count: Int) -> Int { bytes[from ..< from + count].reduce(0) { $0 * 10 + Int($1) - 48 } }
    let month = number(5, 2)
    let year = number(0, 4) - (month <= 2 ? 1 : 0)
    let era = year / 400, inEra = year - era * 400
    let inYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + number(8, 2) - 1
    let days = era * 146_097 + inEra * 365 + inEra / 4 - inEra / 100 + inYear - 719_468
    var part = 0.0
    // An Int overflows past 18 digits; nine already give nanoseconds.
    let digits = min(bytes.count - 21, 9)
    if bytes[19] == 0x2E, digits > 0 { part = Double(number(20, digits)) / pow(10, Double(digits)) }
    return Double(days * 86400 + number(11, 2) * 3600 + number(14, 2) * 60 + number(17, 2)) + part
  }

  /// The last segment that holds the date: after a clock jump back, dates repeat and are too late at first. A date
  /// between two segments counts as the end of the earlier one. A date after the last segment is placed that far past
  /// the end, so that a video too short for it shows as ended.
  private static func place(of date: Double, in segments: [Segment]) -> Double? {
    var hit: Double?
    var earlier: Double?
    var end: Double?
    for one in segments {
      guard let begins = one.date ?? end else { continue }
      end = begins + one.length
      guard begins <= date else { continue }
      earlier = one.place + one.length
      if date < begins + one.length { hit = one.place + date - begins }
    }
    if let hit { return hit }
    guard let end, let earlier else { return nil }
    return earlier + max(0, date - end)
  }

  private static func rewrite(_ lines: [Substring], first: Double, base: URL) -> String {
    let format = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    let port = base.port.map { ":\($0)" } ?? ""
    let host = "\(base.scheme ?? "https")://\(base.host() ?? "")\(port)"
    let folder = host + base.deletingLastPathComponent().path(percentEncoded: true)
    // Searching the text for "://" is slow, and a segment's name seldom has a colon.
    func isAbsolute(_ address: Substring) -> Bool { address.utf8.contains(0x3A) && address.contains("://") }
    func full(_ address: Substring) -> String {
      if isAbsolute(address) { return String(address) }
      return (address.utf8.first == 0x2F ? host : folder) + address
    }
    // A day-long list is several times as large with the folder written on every segment. A list with variables of
    // its own keeps full addresses, so that no two names clash.
    let namesFolder = !lines.contains { $0.utf8.starts(with: "#EXT-X-DEFINE:".utf8) }
    var version = 8 // the first with EXT-X-DEFINE
    var place = 0.0
    var isDated = false
    var written: [String] = []
    for line in lines {
      if line.utf8.first != 0x23 {
        let isInFolder = namesFolder && line.utf8.first != 0x2F && !isAbsolute(line)
        written.append(isInFolder ? "{$b}" + line : full(line))
        continue
      }
      if line.utf8.starts(with: dateTag.utf8) { continue }
      if namesFolder, line.utf8.starts(with: "#EXT-X-VERSION:".utf8) {
        version = max(version, Int(line.dropFirst("#EXT-X-VERSION:".count)) ?? 0)
        continue
      }
      if line == "#EXT-X-DISCONTINUITY" { isDated = false }
      if let length = length(line) {
        // The format cuts off after the milliseconds; the half makes it round.
        if !isDated { written.append(dateTag + Date(timeIntervalSince1970: first + place + 0.0005).formatted(format)) }
        isDated = true
        place += length
      } else if let mark = line.range(of: "URI=\""), let end = line[mark.upperBound...].firstIndex(of: "\"") {
        written.append(line[..<mark.upperBound] + full(line[mark.upperBound ..< end]) + line[end...])
        continue
      }
      written.append(String(line))
    }
    if namesFolder {
      written.insert(contentsOf: ["#EXT-X-VERSION:\(version)", "#EXT-X-DEFINE:NAME=\"b\",VALUE=\"\(folder)\""], at: 1)
    }
    return written.joined(separator: "\n") + "\n"
  }
}
