import Foundation

public struct CountdownAnnouncements: Sendable, Equatable {
  private enum Phase {
    case onHold, calledOff, other
  }

  private var phase: Phase?

  public init() {}

  public mutating func words(for state: NextLaunch.State, name: String) -> String? {
    let before = phase
    let next = nextPhase(for: state, before: before)
    phase = next
    guard let before, before != next else {
      return before == .onHold && next == .other && Self.isRunning(state) ? "\(name): countdown running again." : nil
    }
    switch next {
    case .onHold: return "\(name): countdown on hold."
    case .calledOff: return "\(name): launch called off."
    case .other: return before == .onHold && Self.isRunning(state) ? "\(name): countdown running again." : nil
    }
  }

  private func nextPhase(for state: NextLaunch.State, before: Phase?) -> Phase {
    switch state {
    case .hold: .onHold
    case .calledOff: .calledOff
    case .clockOld: before == .onHold ? .onHold : .other
    case .ticking, .comingUp, .days, .dateOnly, .passed, .none: .other
    }
  }

  private static func isRunning(_ state: NextLaunch.State) -> Bool {
    switch state {
    case .ticking, .comingUp, .days: true
    case .hold, .calledOff, .clockOld, .dateOnly, .passed, .none: false
    }
  }
}
