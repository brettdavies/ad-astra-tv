@testable import AdAstraCore
import AdAstraTestSupport
import Foundation

/// A date jump to a listed date fails the way `DateSeeker` sees it: the player does not move, and the three
/// corrections and the return seek that follow do not move it either. A held date jump lands, then waits for `release()`; the next position seek can be held the same way.
@MainActor
class FlakyPlayer: PlayerControlling {
  private static let seeksAfterAFailedJump = 4

  let inner: FakePlayer
  private let failing: Set<Date>
  private var blockedSeeks = 0
  var onDateSeek: (() -> Void)?
  var holdsDateSeeks = false
  private var gate: CheckedContinuation<Void, Never>?
  private var positionGate: CheckedContinuation<Void, Never>?
  var holdsNextPositionSeek = false
  private(set) var dateTargets: [Date] = []

  init(_ inner: FakePlayer, failing: Set<Date>) {
    self.inner = inner
    self.failing = failing
  }

  var position: Double { inner.position }
  var currentDate: Date? { inner.currentDate }
  var seekableRange: ClosedRange<Double>? { inner.seekableRange }
  var duration: Double? { inner.duration }
  var state: PlayState { inner.state }
  var wantsToPlay: Bool { inner.wantsToPlay }
  var stallCount: Int { inner.stallCount }
  var hostTime: Double { inner.hostTime }
  var isMuted: Bool {
    get { inner.isMuted }
    set { inner.isMuted = newValue }
  }

  var volume: Float {
    get { inner.volume }
    set { inner.volume = newValue }
  }

  var maximumHeight: Int? {
    get { inner.maximumHeight }
    set { inner.maximumHeight = newValue }
  }

  var forwardBuffer: Double {
    get { inner.forwardBuffer }
    set { inner.forwardBuffer = newValue }
  }

  var hasHighNetworkPriority: Bool {
    get { inner.hasHighNetworkPriority }
    set { inner.hasHighNetworkPriority = newValue }
  }

  var waitsToMinimizeStalling: Bool {
    get { inner.waitsToMinimizeStalling }
    set { inner.waitsToMinimizeStalling = newValue }
  }

  func events() -> AsyncStream<PlaybackEvent> { inner.events() }
  func load(_ url: URL, isLive: Bool, fixedPoint: FixedPoint?) {
    inner.load(url, isLive: isLive, fixedPoint: fixedPoint)
  }

  var fixedPoint: FixedPoint? { inner.fixedPoint }
  var clockZero: Double? { inner.clockZero }
  var isReady: Bool { inner.isReady }
  func date(at place: Double) -> Date? { inner.date(at: place) }
  func play() { inner.play() }
  func pause() { inner.pause() }
  func preroll() async -> Bool { await inner.preroll() }
  func start(at seconds: Double, hostTime: Double) { inner.start(at: seconds, hostTime: hostTime) }
  func join(_ group: any SharedPlayback) { inner.join(group) }
  func leaveGroup() { inner.leaveGroup() }
  func stepOut() { inner.stepOut() }
  func stepBack() { inner.stepBack() }
  func close() { inner.close() }

  var isHolding: Bool { gate != nil }

  func release() {
    gate?.resume()
    gate = nil
  }

  var isHoldingPositionSeek: Bool { positionGate != nil }

  func releasePositionSeek() {
    positionGate?.resume()
    positionGate = nil
  }

  func seek(to date: Date) async -> Bool {
    dateTargets.append(date)
    defer { onDateSeek?() }
    guard failing.contains(date) else {
      let landed = await inner.seek(to: date)
      if holdsDateSeeks { await withCheckedContinuation { gate = $0 } }
      return landed
    }
    blockedSeeks = Self.seeksAfterAFailedJump
    return false
  }

  func seek(to seconds: Double, tolerance: Double) async -> Bool {
    guard blockedSeeks == 0 else {
      blockedSeeks -= 1
      return false
    }
    let landed = await inner.seek(to: seconds, tolerance: tolerance)
    if holdsNextPositionSeek {
      holdsNextPositionSeek = false
      await withCheckedContinuation { positionGate = $0 }
    }
    return landed
  }
}
