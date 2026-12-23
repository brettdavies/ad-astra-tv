@testable import AdAstraCore
import AdAstraTestSupport
import Foundation

/// A player that seeks to a date as the app's player does: by position, from the distance between the
/// date and the current date. Seeks stay inside the seekable range, and the dates after `gap.at` run
/// `gap.seconds` later than their positions say.
@MainActor
final class PositionSeekPlayer: FlakyPlayer {
  var gap: (at: Double, seconds: Double)?

  override var currentDate: Date? {
    guard let date = inner.currentDate else { return nil }
    guard let gap, position >= gap.at else { return date }
    return date.addingTimeInterval(gap.seconds)
  }

  override func seek(to date: Date) async -> Bool {
    guard let now = currentDate else { return false }
    return await seek(to: position + date.timeIntervalSince(now), tolerance: DateSeeker.toleranceSeconds)
  }

  override func seek(to seconds: Double, tolerance: Double) async -> Bool {
    let reachable = seekableRange.map { min(max(seconds, $0.lowerBound), $0.upperBound) } ?? seconds
    return await super.seek(to: reachable, tolerance: tolerance)
  }
}
