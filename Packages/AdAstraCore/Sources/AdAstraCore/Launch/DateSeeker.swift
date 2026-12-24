import Foundation

@MainActor
public struct DateSeeker {
  public static let toleranceSeconds: Double = 1
  public static let corrections = 3

  private let player: any PlayerControlling

  public init(player: any PlayerControlling) {
    self.player = player
  }

  /// A `within` under the tolerance keeps correcting at zero tolerance; after the last correction the tolerance still counts.
  public func jump(to date: Date, within aim: Double = DateSeeker.toleranceSeconds) async -> Bool {
    guard !Task.isCancelled else { return false }
    let start = player.position
    _ = await player.seek(to: date)
    for attempt in 0 ... Self.corrections {
      guard !Task.isCancelled else { return false }
      guard let landed = player.currentDate else { break }
      let miss = landed.timeIntervalSince(date)
      if abs(miss) <= aim || (attempt == Self.corrections && abs(miss) <= Self.toleranceSeconds) { return true }
      guard miss.isFinite, attempt < Self.corrections else { break }
      _ = await player.seek(to: player.position - miss, tolerance: 0)
    }
    if start.isFinite { _ = await player.seek(to: start, tolerance: 0) }
    return false
  }
}
