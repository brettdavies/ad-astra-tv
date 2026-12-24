import Foundation

public enum LaunchClock {
  private static let ceiling: Double = 1e9

  public static func text(_ seconds: Double) -> String {
    "T\(seconds < 0 ? "-" : "+")\(clock(whole(abs(seconds), .down)))"
  }

  public static func spoken(_ seconds: Double) -> String {
    let total = whole(abs(seconds), .down)
    guard total > 0 else { return "at liftoff" }
    return "\(units(total)) \(seconds < 0 ? "before" : "after") liftoff"
  }

  public static func remaining(_ seconds: Double) -> String {
    clock(whole(seconds, .up))
  }

  public static func spokenRemaining(_ seconds: Double, words: LaunchWords = LaunchWords()) -> String {
    words.spokenLiftoffIn(units(whole(seconds, .up)))
  }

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
