import Foundation

public enum CountdownFileRules {
  public static let askAheadSeconds = LaunchFile.countdownWindow + 60

  public static func isNeeded(
    state: NextLaunch.State, manifestHasTime: Bool, isOpen: Bool, now: Date
  ) -> Bool {
    if isOpen || !manifestHasTime { return true }
    switch state {
    case .days, .dateOnly: return false
    case let .ticking(remaining, _): return remaining <= askAheadSeconds
    case let .clockOld(planned): return planned.timeIntervalSince(now) <= askAheadSeconds
    case .comingUp, .hold, .calledOff, .passed, .none: return true
    }
  }
}
