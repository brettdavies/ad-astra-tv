import Foundation

public struct ClipPart: Sendable, Equatable {
  public var title: String
  public var start: Date
  public var end: Date

  public var length: Double { end.timeIntervalSince(start) }
}

public struct ClipReel: Sendable, Equatable {
  public static let smallestReel = 2

  public let parts: [ClipPart]

  public init(moments: [Moment], liveEdge: Date?, recordingEnd: Date? = nil) {
    parts = moments.compactMap { moment in
      guard Self.makesAPart(moment.kind), case let .date(date) = moment.place else { return nil }
      let part = ClipPart(
        title: moment.plannedName, start: date.addingTimeInterval(-Double(moment.clipBefore)),
        end: date.addingTimeInterval(Double(moment.clipAfter))
      )
      let isReached = liveEdge.map { part.end <= $0 } ?? true
      // A part that only runs over a recording's end still plays.
      let isHeld = recordingEnd.map { part.start < $0 } ?? true
      return isReached && isHeld ? part : nil
    }
  }

  public var isOffered: Bool { parts.count >= Self.smallestReel }

  public var length: Double { parts.reduce(0) { $0 + $1.length } }

  public var minutes: Int { max(1, Int((length / 60).rounded())) }

  private static func makesAPart(_ kind: MomentKind) -> Bool {
    switch kind {
    case .liftoff, .event(.stageSeparation), .event(.deploy), .event(.landCatch): true
    case .start, .event(.other): false
    }
  }
}
