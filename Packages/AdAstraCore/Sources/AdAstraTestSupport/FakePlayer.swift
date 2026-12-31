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
  public var state: PlayState = .paused {
    didSet { if state == .playing { isDry = false } }
  }

  /// Out of data: the group suspends such a member until it plays again.
  public var isDry = false
  public private(set) var wantsToPlay = false
  public var stallCount = 0
  public var isMuted = false
  public var volume: Float = 1
  public var maximumHeight: Int?
  public var forwardBuffer: Double = 0
  public var hasHighNetworkPriority = false

  public var seekLandsOff: Double = 0
  public var seeksSucceed = true
  public var loadHangs = false
  private var isLoadedHanging = false
  private var isLoading: Bool { loadHangs && isLoadedHanging }
  public private(set) var group: (any SharedPlayback)?
  public private(set) var isSteppedOut = false
  public var log: (@MainActor (String) -> Void)?

  public private(set) var loaded: (url: URL, isLive: Bool)?
  public private(set) var seekTargets: [Double] = []
  public private(set) var dateTargets: [Date] = []
  public var seekFailures = 0
  public var holdsSeeks = false
  public private(set) var isClosed = false
  public private(set) var loadCount = 0

  private var listeners: [UUID: AsyncStream<PlaybackEvent>.Continuation] = [:]
  private var heldSeeks: [CheckedContinuation<Bool, Never>] = []

  private struct Member { weak var player: FakePlayer? }
  private static var rooms: [ObjectIdentifier: [Member]] = [:]

  public var heldSeekCount: Int { heldSeeks.count }

  public init() {}

  public var currentDate: Date? { date(at: position) }

  public var clockZero: Double? {
    guard !isLoading, let fixedPoint, let dateOrigin else { return nil }
    let plain = fixedPoint.date.timeIntervalSince(dateOrigin)
    return plain - (dateShift?(plain) ?? 0) - fixedPoint.clock
  }

  public var isReady: Bool { !isLoading && (fixedPoint == nil ? dateOrigin != nil : clockZero != nil) }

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
    if event == .ready, let other = peers.first(where: \.isReady) { adopt(other) }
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
    loadCount += 1
    loaded = (url, isLive)
    isLoadedHanging = loadHangs
    self.fixedPoint = fixedPoint
    wantsToPlay = false
    state = fixedPoint == nil ? .waiting : .paused
    position = 0
    if isLive { duration = nil }
  }

  public func play() {
    log?("play")
    command(playing: true)
  }

  public func pause() {
    log?("pause")
    command(playing: false)
  }

  public func join(_ group: any SharedPlayback) {
    log?("join")
    self.group = group
    if let other = peers.first(where: \.isReady) { adopt(other) }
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

  public var isSuspended: Bool { isSteppedOut || isDry }

  /// A press that changes nothing here, or from a suspended member, reaches no one else.
  private func command(playing: Bool) {
    let others = (state == .playing) == playing ? [] : peers
    for player in [self] + others { player.set(playing: playing) }
    if !playing, state == .waiting, group != nil { state = .paused }
  }

  private func adopt(_ other: FakePlayer) {
    set(playing: other.wantsToPlay)
    follow(other)
  }

  private var peers: [FakePlayer] {
    guard let group, !isSuspended else { return [] }
    return (Self.rooms[ObjectIdentifier(group)] ?? []).compactMap(\.player).filter { $0 !== self && !$0.isSuspended }
  }

  private func set(playing: Bool) {
    wantsToPlay = playing
    // A stalled player takes the press and stays without data.
    guard !isDry else { return }
    state = playing ? .playing : .paused
    // A real player reports that it plays; in a group that is what lifts a still.
    if playing, group != nil { send(.state(.playing)) }
  }

  private func follow(_ other: FakePlayer) {
    guard let zero = clockZero, let theirs = other.clockZero else { return }
    position = zero + other.position - theirs
  }

  /// Lets the oldest `count` held seeks finish; like a real player's, a held seek does not end when its task is cancelled.
  public func releaseHeldSeeks(_ count: Int = .max) {
    let freed = heldSeeks.prefix(count)
    heldSeeks.removeFirst(freed.count)
    for seek in freed { seek.resume(returning: true) }
  }

  public func seek(to seconds: Double, tolerance: Double) async -> Bool {
    log?("seek")
    seekTargets.append(seconds)
    guard await holdIfAsked(), seeksSucceed, !failsThisSeek() else { return false }
    position = seconds + seekLandsOff
    for player in peers { player.follow(self) }
    return true
  }

  public func seek(to date: Date) async -> Bool {
    dateTargets.append(date)
    guard await holdIfAsked(), seeksSucceed, !failsThisSeek(), let dateOrigin else { return false }
    position = date.timeIntervalSince(dateOrigin) + seekLandsOff
    return true
  }

  /// False once a later seek overtakes this one, which a real player answers at once.
  private func holdIfAsked() async -> Bool {
    for seek in heldSeeks { seek.resume(returning: false) }
    heldSeeks = []
    guard holdsSeeks else { return true }
    return await withCheckedContinuation { heldSeeks.append($0) }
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
