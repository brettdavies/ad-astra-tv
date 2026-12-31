import Foundation

/// A short time after something left the screen by itself, in which a press is taken to have been meant for it.
public struct PressHold: Equatable, Sendable {
  private let since: Date
  private let seconds: Double

  public init(since: Date, seconds: Double) { (self.since, self.seconds) = (since, seconds) }

  /// The app's clock can be set back, so a hold that starts in the future is over.
  public func isHeld(at now: Date) -> Bool { (0 ..< seconds).contains(now.timeIntervalSince(since)) }
}
