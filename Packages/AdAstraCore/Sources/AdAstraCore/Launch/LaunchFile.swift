import Foundation

public enum LaunchStatus: String, Sendable, Equatable {
  case scheduled, holding, scrubbed
  case liftedOff = "lifted-off"
}

public enum EventOutcome: String, Sendable, Equatable {
  case aborted, lost
}

public struct LaunchEvent: Sendable, Equatable {
  public static let defaultClipBefore = 10
  public static let defaultClipAfter = 35

  public var kind: EventKind
  public var title: String
  public var at: Int
  public var isConfirmed: Bool
  public var clipBefore: Int
  public var clipAfter: Int
  public var outcome: EventOutcome?
  public var exactAt: Date?
  public var isSignedOff: Bool

  public init(
    kind: EventKind = .other, title: String, at: Int, isConfirmed: Bool = false,
    clipBefore: Int = LaunchEvent.defaultClipBefore, clipAfter: Int = LaunchEvent.defaultClipAfter,
    outcome: EventOutcome? = nil, exactAt: Date? = nil, isSignedOff: Bool = false
  ) {
    self.kind = kind
    self.title = title
    self.at = at
    self.isConfirmed = isConfirmed
    self.clipBefore = clipBefore
    self.clipAfter = clipAfter
    self.outcome = outcome
    self.exactAt = exactAt
    self.isSignedOff = isSignedOff
  }
}

public struct LaunchFile: Sendable, Equatable {
  public static let freshSeconds: Double = 30
  public static let countdownWindow: Double = 900
  public static let comingUpSeconds: Double = 20
  public static let refreshRange = 5 ... 3600

  public var id: String
  public var generatedAt: Date
  public var refreshSeconds: Int
  public var status: LaunchStatus
  public var plannedLiftoffAt: Date?
  public var plannedPrecision: PlannedPrecision?
  public var liftoffAt: Date?
  public var liftoffExactAt: Date?
  public var clockCheckedAt: Date?
  public var events: [LaunchEvent]
  public var isLiftoffSignedOff: Bool
  public var mission: MissionDetails?

  public init(
    id: String, generatedAt: Date, refreshSeconds: Int = 5, status: LaunchStatus,
    plannedLiftoffAt: Date? = nil, plannedPrecision: PlannedPrecision? = nil, liftoffAt: Date? = nil,
    clockCheckedAt: Date? = nil, events: [LaunchEvent] = [], liftoffExactAt: Date? = nil,
    isLiftoffSignedOff: Bool = false, mission: MissionDetails? = nil
  ) {
    self.id = id
    self.generatedAt = generatedAt
    self.refreshSeconds = refreshSeconds
    self.status = status
    self.plannedLiftoffAt = plannedLiftoffAt
    self.plannedPrecision = plannedPrecision
    self.liftoffAt = liftoffAt
    self.liftoffExactAt = liftoffExactAt
    self.clockCheckedAt = clockCheckedAt
    self.events = events
    self.isLiftoffSignedOff = isLiftoffSignedOff
    self.mission = mission
  }

  public func date(of event: LaunchEvent) -> Date? {
    event.exactAt ?? liftoffAt?.addingTimeInterval(Double(event.at))
  }

  public func isUpdated(within seconds: Double, now: Date) -> Bool {
    StampFreshness.isFresh(generatedAt, within: seconds, now: now)
  }

  var isEnding: Bool { status == .scrubbed || status == .liftedOff }

  public func showsCalledOff(now: Date) -> Bool {
    status == .scrubbed && isUpdated(within: Self.freshSeconds, now: now)
  }

  public func clockIsFresh(now: Date) -> Bool {
    clockCheckedAt.map { StampFreshness.isFresh($0, within: Self.freshSeconds, now: now) } ?? false
  }
}

public struct MomentsFile: Sendable, Equatable {
  public struct Entry: Sendable, Equatable {
    public var title: String
    public var at: Int
  }

  public var videoID: String
  public var entries: [Entry]
}
