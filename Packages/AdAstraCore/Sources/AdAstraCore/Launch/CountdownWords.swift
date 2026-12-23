import Foundation

public struct CountdownWords: Sendable, Equatable {
  public var heading: String?
  public var main: String?
  public var showsClock: Bool
  public var detail: String?
  public var spoken: String?

  public static func make(
    for state: NextLaunch.State, plannedLine: String?, now: Date, calendar: Calendar
  ) -> CountdownWords {
    switch state {
    case let .ticking(remaining, _):
      CountdownWords(
        heading: "Liftoff in", main: LaunchClock.remaining(remaining), showsClock: true, detail: plannedLine,
        spoken: LaunchClock.spokenRemaining(remaining)
      )
    case let .days(count, _):
      daysAhead(count, detail: plannedLine)
    case .comingUp:
      words("Liftoff coming up", detail: plannedLine)
    case .hold:
      words("Countdown on hold", detail: "A new time will show here.")
    case .calledOff:
      words("Launch called off", detail: "A new date will show here.")
    case let .dateOnly(date):
      words(LaunchDateText.day(date, calendar: calendar), detail: "No time yet.")
    case let .clockOld(planned):
      words(plannedTime(planned, now: now, calendar: calendar), detail: "Planned liftoff")
    case .passed, .none:
      CountdownWords(heading: nil, main: nil, showsClock: false, detail: nil, spoken: nil)
    }
  }

  public static func promises(startsAutomatically: Bool, hasBroadcast: Bool) -> [String] {
    guard startsAutomatically else { return [] }
    return (hasBroadcast ? [] : ["No broadcast announced yet."]) + ["The broadcast starts here automatically."]
  }

  private static func daysAhead(_ count: Int, detail: String?) -> CountdownWords {
    let days = "\(count) day\(count == 1 ? "" : "s")"
    return CountdownWords(heading: "Liftoff in", main: days, showsClock: false, detail: detail, spoken: "Liftoff in \(days)")
  }

  private static func words(_ main: String, detail: String?) -> CountdownWords {
    CountdownWords(heading: nil, main: main, showsClock: false, detail: detail, spoken: main)
  }

  private static func plannedTime(_ planned: Date, now: Date, calendar: Calendar) -> String {
    calendar.isDate(planned, inSameDayAs: now)
      ? LaunchDateText.time(planned, calendar: calendar) : LaunchDateText.planned(planned, now: now, calendar: calendar)
  }
}
