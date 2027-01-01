import Foundation

@MainActor
public final class ReelPlayer {
  public static let fadeSeconds: Double = 0.3
  public static let lagSeconds: Double = 2
  static let tickSeconds: Double = 1
  static let jumpTries = 2
  static let seekLimitSeconds: Double = 10

  public enum Ending: Sendable, Equatable { case finished, reachedLive, stopped, scrubbed, movedAway, failed }

  public struct Callbacks {
    public var hold: @MainActor (Bool) -> Void
    public var cover: @MainActor (Bool) -> Void
    public var partStarted: @MainActor (Int) -> Void
    public var ended: @MainActor (Ending) -> Void

    public init(
      hold: @escaping @MainActor (Bool) -> Void = { _ in },
      cover: @escaping @MainActor (Bool) -> Void = { _ in },
      partStarted: @escaping @MainActor (Int) -> Void = { _ in },
      ended: @escaping @MainActor (Ending) -> Void = { _ in }
    ) {
      self.hold = hold
      self.cover = cover
      self.partStarted = partStarted
      self.ended = ended
    }
  }

  public let reel: ClipReel
  public internal(set) var index: Int?
  public private(set) var isRunning = false
  public var isMoving: Bool { task != nil }

  let isLive: Bool
  let player: @MainActor () -> any PlayerControlling
  let time: any TimeSource
  let callbacks: Callbacks
  var task: Task<Void, Never>?
  var baseline: Double?
  var playsOnLanding = false
  weak var watched: (any PlayerControlling)?
  private var isHolding = false
  private var isCovering = false
  private var awaitsPlayback = false

  public init(
    reel: ClipReel, isLive: Bool, player: @escaping @MainActor () -> any PlayerControlling, time: any TimeSource,
    callbacks: Callbacks
  ) {
    self.reel = reel
    self.isLive = isLive
    self.player = player
    self.time = time
    self.callbacks = callbacks
  }

  public func start(plays: Bool = true) {
    guard !isRunning, !reel.parts.isEmpty else { return }
    isRunning = true
    playsOnLanding = plays && !player().wantsToPlay
    travel(from: nil, step: 1)
  }

  public func skip(forward: Bool) {
    guard isRunning, task == nil, let index else { return }
    if forward {
      if index + 1 < reel.parts.count || isLive { travel(from: index, step: 1) }
    } else if index > 0 {
      travel(from: index, step: -1)
    }
  }

  public func tick() {
    guard isRunning, task == nil, let index else { return }
    let current = player()
    if current !== watched {
      watched = current
      awaitsPlayback = true
    }
    if awaitsPlayback {
      guard current.state == .playing else { return }
      awaitsPlayback = false
      guard isInside(reel.parts[index], current) else { return end(.movedAway) }
      baseline = current.position
      return
    }
    let position = current.position
    if let baseline, hasMoved(from: baseline, to: position) { return end(.movedAway) }
    baseline = position
    if let date = current.currentDate, date >= reel.parts[index].end { travel(from: index, step: 1) }
  }

  public func stop() { end(.stopped) }

  public func scrub() { end(.scrubbed) }

  public func close() {
    guard isRunning else { return }
    isRunning = false
    index = nil
    task?.cancel()
    task = nil
    setHold(false)
    setCover(false)
  }

  func end(_ ending: Ending) {
    guard isRunning else { return }
    close()
    callbacks.ended(ending)
  }

  func setHold(_ held: Bool) {
    guard held != isHolding else { return }
    isHolding = held
    callbacks.hold(held)
  }

  func setCover(_ covered: Bool) {
    guard covered != isCovering else { return }
    isCovering = covered
    callbacks.cover(covered)
  }

  func didLand(on part: Int, with current: any PlayerControlling) {
    index = part
    watched = current
    awaitsPlayback = false
    baseline = current.position
    callbacks.partStarted(part)
  }

  func hasMoved(from before: Double, to now: Double) -> Bool {
    let change = now - before
    return change < -Self.lagSeconds || change > Self.tickSeconds + Self.lagSeconds
  }

  private func isInside(_ part: ClipPart, _ current: any PlayerControlling) -> Bool {
    guard let date = current.currentDate else { return false }
    return date >= part.start.addingTimeInterval(-Self.lagSeconds) && date <= part.end.addingTimeInterval(Self.lagSeconds)
  }
}
