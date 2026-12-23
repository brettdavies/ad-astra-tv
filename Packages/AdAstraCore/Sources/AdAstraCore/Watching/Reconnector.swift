import Foundation

/// Counts a dropped stream in one-second steps and says when to try again or give up.
public struct Reconnector: Sendable, Equatable {
  public static let waitLimit: Double = 10
  public static let quickGap: Double = 5
  public static let quickSpan: Double = 60
  public static let slowGap: Double = 15
  public static let giveUpAfter: Double = 3600

  public enum Phase: Sendable, Equatable { case watching, trying, longTrying, gaveUp }
  public enum Step: Sendable, Equatable { case none, attempt, giveUp }

  public private(set) var phase: Phase = .watching
  public private(set) var secondsDown: Double = 0

  private var waited: Double = 0
  private var lastTry: Double = 0

  public init() {}

  public var isDown: Bool { phase == .trying || phase == .longTrying }

  public mutating func tick(isWaiting: Bool, isHeld: Bool = false) -> Step {
    guard !isHeld else { return .none }
    switch phase {
    case .watching:
      return watch(isWaiting: isWaiting)
    case .trying, .longTrying:
      return countDown()
    case .gaveUp:
      return .none
    }
  }

  public mutating func userMoved() {
    waited = 0
  }

  public mutating func itemFailed() -> Step {
    phase == .watching ? begin() : .none
  }

  public mutating func recovered() {
    phase = .watching
    secondsDown = 0
    waited = 0
    lastTry = 0
  }

  private mutating func watch(isWaiting: Bool) -> Step {
    guard isWaiting else {
      waited = 0
      return .none
    }
    waited += 1
    return waited >= Self.waitLimit ? begin() : .none
  }

  private mutating func begin() -> Step {
    phase = .trying
    secondsDown = 0
    lastTry = 0
    waited = 0
    return .attempt
  }

  private mutating func countDown() -> Step {
    secondsDown += 1
    if secondsDown >= Self.giveUpAfter {
      phase = .gaveUp
      return .giveUp
    }
    if secondsDown >= Self.quickSpan { phase = .longTrying }
    let gap = lastTry < Self.quickSpan ? Self.quickGap : Self.slowGap
    guard secondsDown - lastTry >= gap else { return .none }
    lastTry = secondsDown
    return .attempt
  }
}
