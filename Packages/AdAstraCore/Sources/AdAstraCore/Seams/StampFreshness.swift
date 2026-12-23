import Foundation

public enum StampFreshness {
  public static let futureAllowanceSeconds: Double = 30

  public static func isFresh(_ stamp: Date, within seconds: Double, now: Date) -> Bool {
    let age = now.timeIntervalSince(stamp)
    return age >= -futureAllowanceSeconds && age < seconds
  }
}
