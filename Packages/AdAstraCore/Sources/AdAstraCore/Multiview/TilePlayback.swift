import Foundation

public enum TilePhase: Sendable, Equatable {
  case opening, playing, reconnecting, ended, cannotPlay

  public var canGoFullScreen: Bool { self == .opening || self == .playing }
}

public enum TileOutcome: Sendable, Equatable {
  case none
  case attempt(isFirst: Bool)
  case recovered
  case ended
  case cannotPlay
}

public struct TilePlayback: Sendable, Equatable {
  public static let steadySeconds: Double = 30
  /// Longer than an ordinary short buffer, which ends by itself.
  public static let stoppedAfter: Double = 3

  private enum Held: Equatable {
    case failure(Video, closedByRedirect: Bool)
    case end
  }

  public let isLive: Bool
  public private(set) var phase: TilePhase = .opening
  public private(set) var address = StreamAddress()
  public private(set) var isLent = false
  public private(set) var isRelapsing = false

  private var reconnector = Reconnector()
  private var played: Double?
  private var waited: Double = 0
  private var hasStarted = false
  private var catalogSaysEnded = false
  private var isRemoved = false
  private var held: Held?
  /// Set by a hand-over: a start from the player being replaced would cancel the try that replaces it.
  private var awaitsReplacement = false

  public init(isLive: Bool) {
    self.isLive = isLive
  }

  public var secondsDown: Double { reconnector.secondsDown }
  public var isStopped: Bool {
    isLive && !isLent && phase == .playing && max(reconnector.waited, waited) >= Self.stoppedAfter
  }

  /// False from a drop until the stream has held again.
  public var isSteady: Bool { played == nil && !isRelapsing }
  public var isOver: Bool { phase == .ended || phase == .cannotPlay }
  private var ownsFailures: Bool { isLive || hasStarted }

  @discardableResult
  public mutating func started() -> TileOutcome {
    guard !isOver else { return .none }
    if case .failure = held { held = nil }
    hasStarted = true
    guard !awaitsReplacement else { return .none }
    let wasReconnecting = phase == .reconnecting
    phase = .playing
    if reconnector.isDown {
      if wasReconnecting { played = 0 }
    } else {
      reconnector.recovered()
    }
    return wasReconnecting ? .recovered : .none
  }

  @discardableResult
  public mutating func failed(on video: Video, closedByRedirect: Bool) -> TileOutcome {
    guard !isOver else { return .none }
    if isLent {
      held = .failure(video, closedByRedirect: closedByRedirect)
      return .none
    }
    let wasPlain = address.usesPlain
    address.failed(on: video, beforeStart: !hasStarted, closedByRedirect: closedByRedirect)
    let triesPlain = !wasPlain && address.usesPlain && video.captionedStreamURL != nil
    guard ownsFailures || triesPlain else { return finish(.cannotPlay) }
    if played != nil, phase == .playing { return relapse() }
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
  public mutating func tick(isWaiting: Bool, holds: Bool = false) -> TileOutcome {
    guard !isOver, !holds else { return .none }
    if let seconds = played, phase == .playing { return watchRecovery(after: seconds, isWaiting: isWaiting) }
    return outcome(of: reconnector.tick(isWaiting: isWaiting && ownsFailures, isHeld: isLent))
  }

  @discardableResult
  public mutating func attemptFailed(on video: Video, closedByRedirect: Bool) -> TileOutcome {
    address.failed(on: video, beforeStart: false, closedByRedirect: closedByRedirect)
    guard !isLive, !hasStarted, !isOver else { return .none }
    return finish(.cannotPlay)
  }

  @discardableResult
  public mutating func handedOver() -> TileOutcome {
    guard !isOver else { return .none }
    if !isLent { awaitsReplacement = true }
    if played != nil, phase == .playing { return relapse() }
    return outcome(of: reconnector.itemFailed())
  }

  public mutating func revive() {
    guard phase == .ended else { return }
    phase = .opening
    reconnector = Reconnector()
    held = nil
    played = nil
    waited = 0
    isRelapsing = false
    catalogSaysEnded = false
    awaitsReplacement = false
  }

  public mutating func replaced() {
    if case let .failure(video, closedByRedirect) = held {
      address.failed(on: video, beforeStart: false, closedByRedirect: closedByRedirect)
      held = nil
    }
    awaitsReplacement = false
  }

  @discardableResult
  public mutating func removed() -> TileOutcome {
    guard !isOver else { return .none }
    isRemoved = true
    return phase == .reconnecting && !isLent ? finish(.cannotPlay) : .none
  }

  @discardableResult
  public mutating func addressClosed() -> TileOutcome {
    guard !isOver else { return .none }
    return finish(.cannotPlay)
  }

  @discardableResult
  public mutating func retry() -> TileOutcome {
    guard phase == .cannotPlay else { return .none }
    reconnector = Reconnector()
    held = nil
    played = nil
    waited = 0
    isRelapsing = false
    isRemoved = false
    phase = .reconnecting
    return outcome(of: reconnector.itemFailed())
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

  private mutating func watchRecovery(after seconds: Double, isWaiting: Bool) -> TileOutcome {
    guard !isWaiting else {
      waited += 1
      return waited >= Reconnector.waitLimit ? relapse() : .none
    }
    waited = 0
    played = seconds + 1
    if seconds + 1 >= Self.steadySeconds {
      reconnector.recovered()
      played = nil
      isRelapsing = false
    }
    return .none
  }

  private mutating func relapse() -> TileOutcome {
    played = nil
    waited = 0
    isRelapsing = true
    phase = .reconnecting
    return .none
  }

  private mutating func outcome(of step: Reconnector.Step) -> TileOutcome {
    switch step {
    case .none:
      return .none
    case .attempt:
      if catalogSaysEnded { return finish(.ended) }
      if isRemoved { return finish(.cannotPlay) }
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
