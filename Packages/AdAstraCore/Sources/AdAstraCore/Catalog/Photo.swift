import Foundation

public struct Photo: Sendable, Equatable, Identifiable {
  public let id: String
  public let url: URL
  public let credit: String
  public let pageURL: URL?
  public let licenceURL: URL?
  public let changes: String?
  public let pictured: String?
  /// The first moment of the month in UTC, because the exact day isn't known.
  public let takenMonth: Date?

  public init(
    id: String, url: URL, credit: String, pageURL: URL? = nil, licenceURL: URL? = nil, changes: String? = nil,
    pictured: String? = nil, takenMonth: Date? = nil
  ) {
    self.id = id
    self.url = url
    self.credit = credit
    self.pageURL = pageURL
    self.licenceURL = licenceURL
    self.changes = changes
    self.pictured = pictured
    self.takenMonth = takenMonth
  }

  /// "Crew-9 Mission, September 2024", with the part that is unknown left out.
  public var caption: String? {
    var style = Date.FormatStyle(locale: Locale(identifier: "en_US"), calendar: Calendar(identifier: .gregorian))
    style.timeZone = .gmt
    let month = takenMonth?.formatted(style.month(.wide).year())
    let parts = [pictured, month].compactMap(\.self)
    return parts.isEmpty ? nil : parts.joined(separator: ", ")
  }
}
