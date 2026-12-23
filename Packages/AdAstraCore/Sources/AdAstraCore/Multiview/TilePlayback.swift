import Foundation

public enum TilePhase: Sendable, Equatable {
  case opening, playing, reconnecting, ended, cannotPlay
}

public enum TileOutcome: Sendable, Equatable {
  case none
  case attempt(isFirst: Bool)
  case recovered
  case ended
  case cannotPlay
}

public struct TilePlayback: Sendable, Equatable {
  private enum Held: Equatable {
    case failure(Video, closedByRedirect: Bool)
    case end
  }

  public let isLive: Bool
  public private(set) var phase: TilePhase = .opening
  public private(set) var address = StreamAddress()
  public private(set) var isLent = false

  private var reconnector = Reconnector()
  private var hasStarted = false
  private var catalogSaysEnded = false
  private var held: Held?

  public init(isLive: Bool) {
    self.isLive = isLive
  }

  public var secondsDown: Double { reconnector.secondsDown }
  public var isOver: Bool { phase == .ended || phase == .cannotPlay }
  private var ownsFailures: Bool { isLive || hasStarted }

  @discardableResult
  public mutating func started() -> TileOutcome {
    guard !isOver else { return .none }
    hasStarted = true
    let wasDown = reconnector.isDown
    reconnector.recovered()
    phase = .playing
    return wasDown ? .recovered : .none
  }

  @discardableResult
  public mutating func failed(on video: Video, closedByRedirect: Bool) -> TileOutcome {
    guard !isOver else { return .none }
    if isLent {
      held = .failure(video, closedByRedirect: closedByRedirect)
      return .none
    }
    address.failed(on: video, beforeStart: !hasStarted, closedByRedirect: closedByRedirect)
    guard ownsFailures else { return finish(.cannotPlay) }
    return outcome(of: reconnector.itemFailed())
  }

  @discardableResult
  public mutating func ended() -> TileOutcome {
    guard !isOver else { return .none }
    if isLent {
      held = .end
      return .none
    }
    return finish(.ended)
  }

  @discardableResult
  public mutating func catalogEnded(isStopped: Bool) -> TileOutcome {
    guard isLive, !isOver else { return .none }
    catalogSaysEnded = true
    guard !isLent, isStopped || phase == .reconnecting else { return .none }
    return finish(.ended)
  }

  @discardableResult
  public mutating func tick(isWaiting: Bool) -> TileOutcome {
    guard !isOver else { return .none }
    return outcome(of: reconnector.tick(isWaiting: isWaiting && ownsFailures, isHeld: isLent))
  }

  public mutating func attemptFailed(on video: Video, closedByRedirect: Bool) {
    address.failed(on: video, beforeStart: false, closedByRedirect: closedByRedirect)
  }

  @discardableResult
  public mutating func addressClosed() -> TileOutcome {
    guard !isOver else { return .none }
    return finish(.cannotPlay)
  }

  public mutating func lend() {
    isLent = true
  }

  @discardableResult
  public mutating func takeBack(isPlaying: Bool) -> TileOutcome {
    isLent = false
    let pending = held
    held = nil
    switch pending {
    case .end: return ended()
    case let .failure(video, closedByRedirect): return failed(on: video, closedByRedirect: closedByRedirect)
    case nil: return isPlaying ? started() : .none
    }
  }

  private mutating func outcome(of step: Reconnector.Step) -> TileOutcome {
    switch step {
    case .none:
      return .none
    case .attempt:
      if catalogSaysEnded { return finish(.ended) }
      let isFirst = phase != .reconnecting
      phase = .reconnecting
      return .attempt(isFirst: isFirst)
    case .giveUp:
      return finish(.cannotPlay)
    }
  }

  private mutating func finish(_ outcome: TileOutcome) -> TileOutcome {
    phase = outcome == .ended ? .ended : .cannotPlay
    return outcome
  }
}
