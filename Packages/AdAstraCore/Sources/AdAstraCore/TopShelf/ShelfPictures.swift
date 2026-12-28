import Foundation

/// Finds the catalog's titled pictures by the keys the server gives them. The words in a picture are fixed, so a key
/// that is missing gives nil, never the picture of another day or pair.
struct ShelfPictures {
  let addresses: [String: URL]
  let now: Date
  let calendar: Calendar

  func full(_ identifier: String) -> URL? { addresses[identifier] }

  func full(_ identifier: String, planned date: Date) -> URL? {
    addresses["\(identifier)/\(day(date).suffix(5))"]
  }

  /// The year is in the key, as it is in the picture, when it isn't this year.
  func full(_ identifier: String, recorded date: Date) -> URL? {
    let day = day(date)
    return addresses["\(identifier)/\(day.prefix(4) == self.day(now).prefix(4) ? day.suffix(5) : day[...])"]
  }

  func card(_ identifier: String) -> URL? { addresses["card/\(identifier)"] }

  /// Such as "2026-12-29": Gregorian, whatever the viewer's calendar.
  private func day(_ date: Date) -> String {
    date.formatted(Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day())
  }
}
