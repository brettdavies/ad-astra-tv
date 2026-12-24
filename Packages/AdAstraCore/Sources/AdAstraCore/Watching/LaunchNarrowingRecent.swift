import Foundation

struct RecentWindow {
  let usesYear: Bool
  private let start: Date
  private let year: Int
  private let calendar: Calendar

  init(finished: [Video], now: Date, calendar: Calendar) {
    let thisYear = calendar.component(.year, from: now)
    let daysAgo = calendar.date(byAdding: .day, value: -90, to: now) ?? now
    let first = calendar.startOfDay(for: daysAgo)
    let inYear = finished.count { calendar.component(.year, from: $0.date) == thisYear }
    let inDays = finished.count { $0.date >= first }
    self.calendar = calendar
    year = thisYear
    start = first
    usesYear = inYear >= inDays
  }

  func holds(_ date: Date) -> Bool {
    usesYear ? calendar.component(.year, from: date) == year : date >= start
  }
}
