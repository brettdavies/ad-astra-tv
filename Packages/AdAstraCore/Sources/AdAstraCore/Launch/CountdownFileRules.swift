import Foundation

public enum CountdownFileRules {
  public static let askAheadSeconds = LaunchFile.countdownWindow + 60

  public static func isNeeded(state: NextLaunch.State, manifestHasTime: Bool, isOpen: Bool) -> Bool {
    if isOpen || !manifestHasTime { return true }
    switch state {
    case .days, .dateOnly: return false
    case let .ticking(remaining, _): return remaining <= askAheadSeconds
    case .comingUp, .hold, .calledOff, .clockOld, .passed, .none: return true
    }
  }
}
