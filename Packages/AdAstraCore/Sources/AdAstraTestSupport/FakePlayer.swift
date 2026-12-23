import AdAstraCore
import Foundation

@MainActor
public final class FakePlayer: PlayerControlling {
  public var position: Double = 0
  public var dateOrigin: Date?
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

  public private(set) var loaded: (url: URL, isLive: Bool)?
  public private(set) var seekTargets: [Double] = []
  public private(set) var dateTargets: [Date] = []
  public private(set) var startedAt: (seconds: Double, hostTime: Double)?
  public private(set) var isClosed = false

  private var listeners: [UUID: AsyncStream<PlaybackEvent>.Continuation] = [:]

  public init() {}

  public var currentDate: Date? {
    dateOrigin.map { $0.addingTimeInterval(position) }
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

  public func load(_ url: URL, isLive: Bool) {
    loaded = (url, isLive)
    wantsToPlay = false
    state = .waiting
    position = 0
    if isLive { duration = nil }
  }

  public func play() {
    wantsToPlay = true
    state = .playing
  }

  public func pause() {
    wantsToPlay = false
    state = .paused
  }

  public func seek(to seconds: Double, tolerance: Double) async -> Bool {
    seekTargets.append(seconds)
    guard seeksSucceed else { return false }
    position = seconds + seekLandsOff
    return true
  }

  public func seek(to date: Date) async -> Bool {
    dateTargets.append(date)
    guard seeksSucceed, let dateOrigin else { return false }
    position = date.timeIntervalSince(dateOrigin) + seekLandsOff
    return true
  }

  public func preroll() async -> Bool {
    prerollSucceeds
  }

  public func start(at seconds: Double, hostTime: Double) {
    startedAt = (seconds, hostTime)
    position = seconds
    wantsToPlay = true
    state = .playing
  }

  public func close() {
    isClosed = true
    wantsToPlay = false
    state = .paused
    for listener in listeners.values { listener.finish() }
    listeners = [:]
  }
}
