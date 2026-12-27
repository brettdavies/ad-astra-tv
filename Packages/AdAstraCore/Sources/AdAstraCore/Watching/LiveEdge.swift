import Foundation

public enum LiveEdge {
  public static let slackSeconds: Double = 15
  public static let tolerance: Double = 3

  public static func secondsBehind(position: Double, seekable: ClosedRange<Double>?) -> Double? {
    guard let seekable, position.isFinite else { return nil }
    return max(0, seekable.upperBound - position)
  }

  public static func label(secondsBehind: Double?) -> String? {
    guard let secondsBehind, secondsBehind.isFinite, secondsBehind > slackSeconds else { return nil }
    guard secondsBehind >= 60 else { return "Less than a minute behind" }
    return Length(seconds: Int(secondsBehind / 60) * 60).text + " behind"
  }

  /// A label's hours in full, because VoiceOver reads "h" as a letter.
  public static func spoken(_ label: String) -> String {
    label.replacing(/\b([0-9]+) h(?: ([0-9]+) min)?\b/) { match in
      let (hours, minutes) = (Int(match.1) ?? 0, match.2.flatMap { Int($0) } ?? 0)
      return Length(seconds: (hours * 60 + minutes) * 60).spoken
    }
  }

  public static func target(in range: ClosedRange<Double>) -> Double { range.upperBound }

  public static func start(of range: ClosedRange<Double>) -> Double { range.lowerBound }
}
