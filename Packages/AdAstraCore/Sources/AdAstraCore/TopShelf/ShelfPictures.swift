import Foundation

/// Finds the catalog's titled pictures by the keys the server gives them. The words in a picture are fixed, so a key
/// that is missing gives nil, never the picture of another day or pair.
struct ShelfPictures {
  let addresses: [String: URL]
  let now: Date
  let calendar: Calendar

  /// One item's pictures in both styles, always looked up together.
  struct Found {
    let full: URL?
    let card: URL?
  }

  enum Day {
    case none
    case planned(Date)
    /// The year is in the key, as it is in the picture, when it isn't this year.
    case recorded(Date)
  }

  func find(_ identifier: String, on day: Day = .none) -> Found {
    Found(full: addresses[identifier + suffix(day)], card: addresses["card/\(identifier)"])
  }

  private func suffix(_ day: Day) -> String {
    switch day {
    case .none: return ""
    case let .planned(date): return "/\(self.day(date).suffix(5))"
    case let .recorded(date):
      let day = self.day(date)
      return "/\(day.prefix(4) == self.day(now).prefix(4) ? day.suffix(5) : day[...])"
    }
  }

  /// Such as "2026-12-29": Gregorian, whatever the viewer's calendar.
  private func day(_ date: Date) -> String {
    date.formatted(Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day())
  }
}
