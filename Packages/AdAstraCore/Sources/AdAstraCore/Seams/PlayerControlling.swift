import Foundation

public enum PlayState: Sendable { case paused, waiting, playing }

public enum PlaybackEvent: Sendable, Equatable {
  case ready, firstFrame, state(PlayState), stalled, resumed, failed(String), ended
}

/// A date in a recording and the place on the shared clock it gets.
public struct FixedPoint: Sendable, Equatable {
  public let date: Date
  public let clock: Double

  public init(date: Date, clock: Double) {
    self.date = date
    self.clock = clock
  }
}

/// What players share to stay in step; each kind of player knows how to join its own.
@MainActor public protocol SharedPlayback: AnyObject {}

@MainActor public protocol PlayerControlling: AnyObject {
  var position: Double { get }
  var currentDate: Date? { get } // the recording's own
  var fixedPoint: FixedPoint? { get } // the one the video was loaded with
  var clockZero: Double? { get } // where the shared clock's 0 is in the video; nil without a fixed point
  var isReady: Bool { get } // loaded, and with a fixed point also dated from it
  var seekableRange: ClosedRange<Double>? { get }
  var duration: Double? { get } // nil while live
  var state: PlayState { get }
  var wantsToPlay: Bool { get } // the app's last request; a system pause leaves it set
  var stallCount: Int { get }
  var hostTime: Double { get }
  var isMuted: Bool { get set }
  var volume: Float { get set }
  var maximumHeight: Int? { get set } // nil: no limit
  var forwardBuffer: Double { get set } // 0: the player decides
  var hasHighNetworkPriority: Bool { get set }
  var waitsToMinimizeStalling: Bool { get set }
  func events() -> AsyncStream<PlaybackEvent> // a new stream per call
  func load(_ url: URL, isLive: Bool, fixedPoint: FixedPoint?)
  func date(at place: Double) -> Date? // the recording's own date at a place in the video
  func play()
  func pause()
  func seek(to seconds: Double, tolerance: Double) async -> Bool
  func seek(to date: Date) async -> Bool
  func preroll() async -> Bool
  func start(at seconds: Double, hostTime: Double)
  func join(_ group: any SharedPlayback) // from then on play, pause and seek reach every member
  func leaveGroup()
  func stepOut() // stays a member that sends nothing and follows nothing
  func stepBack() // proposes its own place to the others
  func close()
}

public extension PlayerControlling {
  var wantsToPlay: Bool { state != .paused }

  func load(_ url: URL, isLive: Bool) { load(url, isLive: isLive, fixedPoint: nil) }
}
