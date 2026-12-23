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
    return "\(Int(secondsBehind / 60)) min behind"
  }

  public static func target(in range: ClosedRange<Double>) -> Double { range.upperBound }

  public static func start(of range: ClosedRange<Double>) -> Double { range.lowerBound }
}
