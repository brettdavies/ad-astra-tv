import AdAstraCore
import Foundation

@MainActor
public final class FakePlayer: PlayerControlling {
  public var position: Double = 0
  public var dateOrigin: Date?
  public var dateShift: (@MainActor (Double) -> Double)?
  public private(set) var fixedPoint: FixedPoint?
  public var seekableRange: ClosedRange<Double>?
  public var duration: Double?
  public var state: PlayState = .paused
  public private(set) var wantsToPlay = false
  public var stallCount = 0
  public var hostTime: Double = 0
  public var isMuted = false
  public var volume: Float = 1
  public var maximumHeight: Int?
  public var forwardBuffer: Double = 0
  public var hasHighNetworkPriority = false
  public var waitsToMinimizeStalling = true

  public var seekLandsOff: Double = 0
  public var seeksSucceed = true
  public var prerollSucceeds = true
  public var loadHangs = false
  public private(set) var group: (any SharedPlayback)?
  public private(set) var isSteppedOut = false
  public var log: (@MainActor (String) -> Void)?

  public private(set) var loaded: (url: URL, isLive: Bool)?
  public private(set) var seekTargets: [Double] = []
  public private(set) var dateTargets: [Date] = []
  public private(set) var starts: [Start] = []
  public var prerollFailures = 0
  public var prerollHangs = false
  public var seekFailures = 0
  public var holdsSeeks = false
  public private(set) var isClosed = false

  private var listeners: [UUID: AsyncStream<PlaybackEvent>.Continuation] = [:]
  private var heldSeeks: [CheckedContinuation<Void, Never>] = []

  private struct Member { weak var player: FakePlayer? }
  private static var rooms: [ObjectIdentifier: [Member]] = [:]

  public var heldSeekCount: Int { heldSeeks.count }

  public struct Start: Equatable, Sendable {
    public let seconds: Double
    public let hostTime: Double
    public let waited: Bool

    public init(seconds: Double, hostTime: Double, waited: Bool) {
      self.seconds = seconds
      self.hostTime = hostTime
      self.waited = waited
    }
  }

  public var startedAt: (seconds: Double, hostTime: Double)? {
    starts.last.map { ($0.seconds, $0.hostTime) }
  }

  public init() {}

  public var currentDate: Date? { date(at: position) }

  public var clockZero: Double? {
    guard let fixedPoint, let dateOrigin else { return nil }
    return fixedPoint.date.timeIntervalSince(dateOrigin) - fixedPoint.clock
  }

  public var isReady: Bool { !loadHangs && (fixedPoint == nil ? dateOrigin != nil : clockZero != nil) }

  public func date(at place: Double) -> Date? {
    dateOrigin.map { $0.addingTimeInterval(place + (dateShift?(place) ?? 0)) }
  }

  public func events() -> AsyncStream<PlaybackEvent> {
    AsyncStream { continuation in
      let id = UUID()
      listeners[id] = continuation
      continuation.onTermination = { [weak self] _ in
        Task { @MainActor in self?.listeners[id] = nil }
      }
    }
  }

  public func send(_ event: PlaybackEvent) {
    for listener in listeners.values { listener.yield(event) }
  }

  public func fail(_ message: String) {
    state = .paused
    send(.failed(message))
  }

  public func advance(by seconds: Double) {
    guard state == .playing else { return }
    position += seconds
    if let range = seekableRange, duration == nil {
      seekableRange = (range.lowerBound + seconds) ... (range.upperBound + seconds)
    }
    if let duration, position >= duration {
      position = duration
      wantsToPlay = false
      state = .paused
      send(.ended)
    }
  }

  public func load(_ url: URL, isLive: Bool, fixedPoint: FixedPoint?) {
    loaded = (url, isLive)
    self.fixedPoint = fixedPoint
    wantsToPlay = false
    state = fixedPoint == nil ? .waiting : .paused
    position = 0
    if isLive { duration = nil }
  }

  public func play() {
    log?("play")
    for player in [self] + peers { player.set(playing: true) }
  }

  public func pause() {
    log?("pause")
    for player in [self] + peers { player.set(playing: false) }
  }

  public func join(_ group: any SharedPlayback) {
    log?("join")
    self.group = group
    if let other = peers.first {
      set(playing: other.wantsToPlay)
      follow(other)
    }
    Self.rooms[ObjectIdentifier(group), default: []].append(Member(player: self))
  }

  public func leaveGroup() {
    guard let group else { return }
    Self.rooms[ObjectIdentifier(group)]?.removeAll { $0.player === self || $0.player == nil }
    self.group = nil
    isSteppedOut = false
  }

  public func stepOut() {
    isSteppedOut = true
  }

  public func stepBack() {
    isSteppedOut = false
    for player in peers { player.follow(self) }
  }

  private var peers: [FakePlayer] {
    guard let group, !isSteppedOut else { return [] }
    return (Self.rooms[ObjectIdentifier(group)] ?? []).compactMap(\.player).filter { $0 !== self && !$0.isSteppedOut }
  }

  private func set(playing: Bool) {
    wantsToPlay = playing
    state = playing ? .playing : .paused
  }

  private func follow(_ other: FakePlayer) {
    guard let zero = clockZero, let theirs = other.clockZero else { return }
    position = zero + other.position - theirs
  }

  /// Lets the oldest `count` held seeks finish; like a real player's, a held seek does not end when its task is cancelled.
  public func releaseHeldSeeks(_ count: Int = .max) {
    let freed = heldSeeks.prefix(count)
    heldSeeks.removeFirst(freed.count)
    for seek in freed { seek.resume() }
  }

  public func seek(to seconds: Double, tolerance: Double) async -> Bool {
    log?("seek")
    seekTargets.append(seconds)
    await holdIfAsked()
    guard seeksSucceed, !failsThisSeek() else { return false }
    position = seconds + seekLandsOff
    for player in peers { player.follow(self) }
    return true
  }

  public func seek(to date: Date) async -> Bool {
    dateTargets.append(date)
    await holdIfAsked()
    guard seeksSucceed, !failsThisSeek(), let dateOrigin else { return false }
    position = date.timeIntervalSince(dateOrigin) + seekLandsOff
    return true
  }

  public func preroll() async -> Bool {
    if prerollHangs {
      try? await Task.sleep(for: .seconds(86400))
      return false
    }
    if prerollFailures > 0 {
      prerollFailures -= 1
      return false
    }
    return prerollSucceeds
  }

  public func start(at seconds: Double, hostTime: Double) {
    starts.append(Start(seconds: seconds, hostTime: hostTime, waited: waitsToMinimizeStalling))
    guard !waitsToMinimizeStalling else { return }
    position = seconds
    wantsToPlay = true
    state = .playing
  }

  private func holdIfAsked() async {
    guard holdsSeeks else { return }
    await withCheckedContinuation { heldSeeks.append($0) }
  }

  private func failsThisSeek() -> Bool {
    guard seekFailures > 0 else { return false }
    seekFailures -= 1
    return true
  }

  public func close() {
    leaveGroup()
    isClosed = true
    wantsToPlay = false
    state = .paused
    for listener in listeners.values { listener.finish() }
    listeners = [:]
  }
}
