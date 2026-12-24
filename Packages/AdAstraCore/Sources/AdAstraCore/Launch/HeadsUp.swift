import Foundation

public enum HeadsUp {
  public static let eventWindow: Double = 300
  public static let eventComingUp: Double = 30
  public static let afterLiftoffFreshSeconds: Double = 120

  public static let holdText = "Countdown on hold"
  public static let liftoffComingUpText = "Liftoff coming up"

  public static func label(file: LaunchFile?, pictureDate: Date, now: Date, words: LaunchWords = LaunchWords()) -> String? {
    guard let file else { return nil }
    switch file.status {
    case .scheduled: return liftoffLabel(file, pictureDate: pictureDate, now: now, words: words)
    case .holding: return file.clockIsFresh(now: now) ? holdText : nil
    case .scrubbed: return file.showsCalledOff(now: now) ? words.scrubbed : nil
    case .liftedOff: return eventLabel(file, pictureDate: pictureDate, now: now, words: words)
    }
  }

  private static func liftoffLabel(
    _ file: LaunchFile, pictureDate: Date, now: Date, words: LaunchWords
  ) -> String? {
    guard file.clockIsFresh(now: now), file.plannedPrecision == .minute, let planned = file.plannedLiftoffAt else {
      return nil
    }
    let remaining = planned.timeIntervalSince(pictureDate)
    guard (0 ... LaunchFile.countdownWindow).contains(remaining) else { return nil }
    return remaining.rounded(.up) > LaunchFile.comingUpSeconds
      ? words.liftoffIn(LaunchClock.remaining(remaining)) : liftoffComingUpText
  }

  private static func eventLabel(
    _ file: LaunchFile, pictureDate: Date, now: Date, words: LaunchWords
  ) -> String? {
    guard file.isUpdated(within: afterLiftoffFreshSeconds, now: now), let liftoff = file.liftoffAt,
          pictureDate >= liftoff
    else { return nil }
    let ahead = file.events.compactMap { event in
      file.date(of: event).map { (title: words.eventName(event.title), remaining: $0.timeIntervalSince(pictureDate)) }
    }.filter { $0.remaining > 0 }
    guard let next = ahead.min(by: { $0.remaining < $1.remaining }), next.remaining <= eventWindow else { return nil }
    if next.remaining <= eventComingUp { return "\(next.title) coming up" }
    return "\(next.title) in about \(max(1, Int((next.remaining / 60).rounded()))) min"
  }
}
