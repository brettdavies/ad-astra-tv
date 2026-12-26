import Foundation

public enum LaunchClock {
  private static let ceiling: Double = 1e9

  public static func text(_ seconds: Double) -> String {
    "T\(seconds < 0 ? "-" : "+")\(clock(whole(abs(seconds), .down)))"
  }

  static func sinceLiftoff(_ seconds: Int) -> String {
    "\(clock(seconds)) after liftoff"
  }

  public static func spoken(_ seconds: Double) -> String {
    let total = whole(abs(seconds), .down)
    guard total > 0 else { return "at liftoff" }
    return "\(units(total)) \(seconds < 0 ? "before" : "after") liftoff"
  }

  public static func liftoffText(_ seconds: Double) -> String { text(seconds, around: "Liftoff") }

  public static func landingText(_ seconds: Double) -> String { text(seconds, around: "Landing") }

  /// "Landing in 0:24" counting down, "Landing" for the first seconds, then "0:12 after landing".
  private static func text(_ seconds: Double, around event: String) -> String {
    if seconds < 0 { return "\(event) in \(clock(countdown(seconds)))" }
    guard seconds >= LandingRules.wordSeconds else { return event }
    return "\(clock(whole(seconds, .down))) after \(event.lowercased())"
  }

  public static func liftoffSpoken(_ seconds: Double) -> String { spoken(seconds, around: "Liftoff") }

  public static func landingSpoken(_ seconds: Double) -> String { spoken(seconds, around: "Landing") }

  private static func spoken(_ seconds: Double, around event: String) -> String {
    if seconds < 0 { return "\(event) in \(units(countdown(seconds)))" }
    guard seconds >= LandingRules.wordSeconds else { return event }
    return "\(units(whole(seconds, .down))) after \(event.lowercased())"
  }

  public static func remaining(_ seconds: Double) -> String {
    clock(whole(seconds, .up))
  }

  public static func spokenRemaining(_ seconds: Double, words: LaunchWords = LaunchWords()) -> String {
    words.spokenLiftoffIn(units(whole(seconds, .up)))
  }

  /// Whole seconds left, rounded up. A start's zero is mapped to within 0.01 s of its aim and the player stamps its
  /// position to its own timescale, so a clock a few hundredths short of a whole second still reads that second.
  private static func countdown(_ seconds: Double) -> Int {
    max(1, whole(-seconds - countdownSlack, .up))
  }

  private static let countdownSlack: Double = 0.05

  private static func whole(_ value: Double, _ rule: FloatingPointRoundingRule) -> Int {
    guard value.isFinite else { return 0 }
    return Int(min(max(value, 0), ceiling).rounded(rule))
  }

  private static func clock(_ total: Int) -> String {
    let (hours, minutes, seconds) = (total / 3600, total % 3600 / 60, total % 60)
    let tail = String(format: "%02d", seconds)
    return hours > 0 ? "\(hours):\(String(format: "%02d", minutes)):\(tail)" : "\(minutes):\(tail)"
  }

  static func units(_ total: Int) -> String {
    let parts = [(total / 3600, "hour"), (total % 3600 / 60, "minute"), (total % 60, "second")]
      .filter { $0.0 > 0 }
      .map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }
    return parts.isEmpty ? "0 seconds" : parts.joined(separator: " ")
  }
}
