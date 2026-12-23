import Foundation

public enum PlayState: Sendable { case paused, waiting, playing }

public enum PlaybackEvent: Sendable, Equatable {
  case ready, firstFrame, state(PlayState), stalled, resumed, failed(String), ended
}

@MainActor public protocol PlayerControlling: AnyObject {
  var position: Double { get }
  var currentDate: Date? { get }
  var seekableRange: ClosedRange<Double>? { get }
  var duration: Double? { get } // nil while live
  var state: PlayState { get }
  var wantsToPlay: Bool { get }          // the app's last request; a system pause leaves it set
  var stallCount: Int { get }
  var hostTime: Double { get }
  var isMuted: Bool { get set }
  var volume: Float { get set }
  var maximumHeight: Int? { get set } // nil: no limit
  var forwardBuffer: Double { get set } // 0: the player decides
  var hasHighNetworkPriority: Bool { get set }
  var waitsToMinimizeStalling: Bool { get set }
  func events() -> AsyncStream<PlaybackEvent> // a new stream per call
  func load(_ url: URL, isLive: Bool)
  func play()
  func pause()
  func seek(to seconds: Double, tolerance: Double) async -> Bool
  func seek(to date: Date) async -> Bool
  func preroll() async -> Bool
  func start(at seconds: Double, hostTime: Double)
  func close()
}

extension PlayerControlling {
  public var wantsToPlay: Bool { state != .paused }
}
