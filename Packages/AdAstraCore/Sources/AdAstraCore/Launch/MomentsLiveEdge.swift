import Foundation

public extension Moments {
  static func liveEdge(currentDate: Date?, position: Double, seekable: ClosedRange<Double>?) -> Date? {
    guard let currentDate, let seekable, position.isFinite else { return nil }
    return currentDate.addingTimeInterval(seekable.upperBound - position)
  }

  /// A live video with no date to compare against lists nothing, because every launch moment is placed by date.
  /// An outcome also waits for `reached`, the furthest picture date the viewer has seen: the live edge is ahead of
  /// a viewer who is behind, so going by it would give the result away.
  static func list(
    from file: LaunchFile?, isLive: Bool, liveEdge: Date?, reached: Date? = nil, words: LaunchWords = LaunchWords()
  ) -> [Moment] {
    guard isLive else { return list(from: file, liveEdge: nil, words: words) }
    guard let liveEdge else { return [] }
    return list(from: file, liveEdge: liveEdge, outcomesUntil: reached ?? .distantPast, words: words)
  }

  static func offset(position: Double, isLive: Bool, seekable: ClosedRange<Double>?) -> Double {
    isLive ? position - (seekable?.lowerBound ?? 0) : position
  }

  static func target(of moment: Moment, isLive: Bool, seekable: ClosedRange<Double>?) -> VideoPlace? {
    guard moment.kind == .start, isLive else { return moment.startPlace }
    return seekable.map { .position(LiveEdge.start(of: $0)) }
  }
}
