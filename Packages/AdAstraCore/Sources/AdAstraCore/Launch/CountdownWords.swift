import Foundation

public struct CountdownWords: Sendable, Equatable {
  public var heading: String?
  public var main: String?
  public var showsClock: Bool
  public var detail: String?
  public var spoken: String?

  public static func make(
    for state: NextLaunch.State, plannedLine: String?, now: Date, calendar: Calendar, words: LaunchWords = LaunchWords()
  ) -> CountdownWords {
    switch state {
    case let .ticking(remaining, _):
      CountdownWords(
        heading: words.liftoffHeading, main: LaunchClock.remaining(remaining), showsClock: true, detail: plannedLine,
        spoken: LaunchClock.spokenRemaining(remaining, words: words)
      )
    case let .days(count, _):
      daysAhead(count, detail: plannedLine, words: words)
    case .comingUp:
      message("Liftoff coming up", detail: plannedLine)
    case .hold:
      message("Countdown on hold", detail: "A new time will show here.")
    case .calledOff:
      message(words.scrubbed, detail: "A new date will show here.")
    case let .dateOnly(date):
      message(LaunchDateText.day(date, calendar: calendar), detail: "No time yet.")
    case let .clockOld(planned):
      message(plannedTime(planned, now: now, calendar: calendar), detail: "Planned liftoff")
    case .passed, .none:
      CountdownWords(heading: nil, main: nil, showsClock: false, detail: nil, spoken: nil)
    }
  }

  /// The launch has lifted off, and nothing of its own is live.
  public static let liftoffAlone = message("Liftoff.", detail: "No livestream has started.")
  public static let liftoffAloneAnnouncement =
    [liftoffAlone.main, liftoffAlone.detail].compactMap(\.self).joined(separator: " ")

  public static func promises(startsAutomatically: Bool, hasBroadcast: Bool) -> [String] {
    guard startsAutomatically else { return [] }
    return (hasBroadcast ? [] : ["No livestream announced yet."]) + ["The livestream starts here automatically."]
  }

  private static func daysAhead(_ count: Int, detail: String?, words: LaunchWords) -> CountdownWords {
    let days = "\(count) day\(count == 1 ? "" : "s")"
    return CountdownWords(
      heading: words.liftoffHeading, main: days, showsClock: false, detail: detail, spoken: words.spokenLiftoffIn(days)
    )
  }

  private static func message(_ main: String, detail: String?) -> CountdownWords {
    CountdownWords(heading: nil, main: main, showsClock: false, detail: detail, spoken: main)
  }

  private static func plannedTime(_ planned: Date, now: Date, calendar: Calendar) -> String {
    let text = LaunchDateText.planned(planned, now: now, calendar: calendar)
    return text.prefix(1).uppercased() + text.dropFirst()
  }
}
