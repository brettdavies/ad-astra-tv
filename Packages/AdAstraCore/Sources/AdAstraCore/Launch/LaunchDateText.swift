import Foundation

public enum LaunchDateText {
  private static let fallbackLocale = Locale(identifier: "en_US")

  public static func time(_ date: Date, calendar: Calendar) -> String {
    date.formatted(
      Date.FormatStyle(
        date: .omitted, time: .shortened, locale: calendar.locale ?? fallbackLocale, calendar: calendar,
        timeZone: calendar.timeZone
      )
    ).replacingOccurrences(of: "\u{202F}", with: " ")
  }

  public static func day(_ date: Date, calendar: Calendar) -> String {
    date.formatted(
      Date.FormatStyle(
        locale: calendar.locale ?? fallbackLocale, calendar: calendar, timeZone: calendar.timeZone
      ).month(.wide).day()
    )
  }

  public static func planned(_ date: Date, now: Date, calendar: Calendar) -> String {
    phrase(date, now: now, calendar: calendar, joiner: " at ")
  }

  public static func button(_ date: Date, now: Date, calendar: Calendar) -> String {
    phrase(date, now: now, calendar: calendar, joiner: ", ")
  }

  private static func phrase(_ date: Date, now: Date, calendar: Calendar, joiner: String) -> String {
    let clock = time(date, calendar: calendar)
    guard !calendar.isDate(date, inSameDayAs: now) else { return "today at \(clock)" }
    return day(date, calendar: calendar) + joiner + clock
  }
}
