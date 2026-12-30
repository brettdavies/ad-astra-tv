@testable import AdAstraCore
import AdAstraTestSupport
import Foundation

@MainActor
final class GapPlayer: PlayerControlling {
  let origin = Fixture.liftoff
  var position: Double = 500
  var firstDateJumpLandsLate: Double = 0
  var secondsSeekLandsOff: Double = 0
  var hasDates = true
  var reportsSuccess = true
  var correctionLandsOff: [Double] = []
  var onDateSeek: (() -> Void)?
  private(set) var dateTargets: [Date] = []
  private(set) var secondTargets: [Double] = []
  private(set) var tolerances: [Double] = []

  var currentDate: Date? { date(at: position) }
  var fixedPoint: FixedPoint? { nil }
  var clockZero: Double? { nil }
  var isReady: Bool { true }
  var seekableRange: ClosedRange<Double>? { nil }
  var duration: Double? { 90000 }
  var state: PlayState = .playing
  var stallCount = 0
  var hostTime: Double = 0
  var isMuted = false
  var volume: Float = 1
  var maximumHeight: Int?
  var forwardBuffer: Double = 0
  var hasHighNetworkPriority = false
  var waitsToMinimizeStalling = true

  func events() -> AsyncStream<PlaybackEvent> { AsyncStream { $0.finish() } }
  func load(_ url: URL, isLive: Bool, fixedPoint: FixedPoint?) {}
  func date(at place: Double) -> Date? { hasDates ? origin.addingTimeInterval(place) : nil }
  func play() {}
  func pause() {}
  func preroll() async -> Bool { true }
  func start(at seconds: Double, hostTime: Double) {}
  func join(_: any SharedPlayback) {}
  func leaveGroup() {}
  func stepOut() {}
  func stepBack() {}
  func close() {}

  func seek(to date: Date) async -> Bool {
    dateTargets.append(date)
    position = date.timeIntervalSince(origin) + (dateTargets.count == 1 ? firstDateJumpLandsLate : 0)
    onDateSeek?()
    return reportsSuccess
  }

  func seek(to seconds: Double, tolerance: Double) async -> Bool {
    secondTargets.append(seconds)
    tolerances.append(tolerance)
    position = seconds + (correctionLandsOff.isEmpty ? secondsSeekLandsOff : correctionLandsOff.removeFirst())
    return true
  }
}
