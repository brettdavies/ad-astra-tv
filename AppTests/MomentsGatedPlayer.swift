import AdAstraCore
import AdAstraTestSupport
import Foundation

@MainActor
final class GatedPlayer: PlayerControlling {
  let inner = FakePlayer()
  private var gate: CheckedContinuation<Void, Never>?

  private(set) var seeks = 0
  var isHolding: Bool { gate != nil }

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

  /// A running AVPlayer reports the target as its position while the seek is still under way.
  func seek(to seconds: Double, tolerance: Double) async -> Bool {
    seeks += 1
    let landed = await inner.seek(to: seconds, tolerance: tolerance)
    await hold()
    return landed
  }

  func seek(to date: Date) async -> Bool {
    seeks += 1
    let landed = await inner.seek(to: date)
    await hold()
    return landed
  }

  func release() {
    gate?.resume()
    gate = nil
  }

  private func hold() async {
    await withCheckedContinuation { gate = $0 }
  }
}
