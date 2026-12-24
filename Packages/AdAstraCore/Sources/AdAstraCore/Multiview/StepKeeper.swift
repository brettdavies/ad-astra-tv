import Foundation

public struct StepReading: Sendable, Equatable {
  public let id: String
  public let position: Double
  public let clock: Double?

  public init(id: String, position: Double, clock: Double?) {
    self.id = id
    self.position = position
    self.clock = clock
  }
}

public struct StepStart: Sendable, Equatable {
  public let id: String
  public let at: Double
}

public struct StepPlan: Sendable, Equatable {
  public let hostTime: Double
  public let starts: [StepStart]
}

public enum StepVerdict: Sendable, Equatable {
  case settling, inStep
  case correct(StepPlan)
  case startAgain(clock: Double)
}

public struct StepKeeper: Sendable, Equatable {
  public static let toleranceSeconds = 0.02
  public static let headStart = 1.0
  public static let maxCorrections = 2
  public static let settleSeconds = 1.5
  public static let startAgainSeconds = 5.0

  public private(set) var lastStart: Double?
  private var corrections = 0

  public init() {}

  public mutating func started(at hostTime: Double) {
    lastStart = hostTime
    corrections = 0
  }

  private static func pictures(off readings: [StepReading], leader: String) -> Set<String> {
    guard let lead = readings.first(where: { $0.id == leader })?.clock else { return [] }
    let others = readings.filter { $0.id != leader }
    return Set(others.filter { $0.clock.map { abs($0 - lead) > toleranceSeconds } ?? false }.map(\.id))
  }

  public static func largestMiss(_ readings: [StepReading], leader: String) -> Double {
    guard let lead = readings.first(where: { $0.id == leader })?.clock else { return 0 }
    return readings.filter { $0.id != leader }.compactMap { $0.clock.map { abs($0 - lead) } }.max() ?? 0
  }

  /// A playing leader moves on by the head start before the shared moment arrives, so its start is that far ahead.
  public static func plan(
    _ readings: [StepReading], leader: String, isPlaying: Bool, hostTime: Double, aligns: Bool
  ) -> StepPlan {
    let lead = readings.first { $0.id == leader }?.clock
    let ahead = isPlaying ? headStart : 0
    let starts = readings.map { reading in
      let move = aligns ? zip2(lead, reading.clock).map { $0 - $1 } ?? 0 : 0
      return StepStart(id: reading.id, at: reading.position + move + ahead)
    }
    return StepPlan(hostTime: hostTime + headStart, starts: starts)
  }

  public mutating func check(
    _ readings: [StepReading], leader: String, isPlaying: Bool, hostTime: Double
  ) -> StepVerdict {
    if let last = lastStart, hostTime < last + Self.settleSeconds { return .settling }
    let off = Self.pictures(off: readings, leader: leader)
    guard !off.isEmpty else { return finished() }
    let lead = readings.first { $0.id == leader }?.clock
    if let lead, Self.largestMiss(readings, leader: leader) > Self.startAgainSeconds { return .startAgain(clock: lead) }
    guard corrections < Self.maxCorrections else { return finished() }
    lastStart = hostTime
    corrections += 1
    let everyone = Self.plan(readings, leader: leader, isPlaying: isPlaying, hostTime: hostTime, aligns: true)
    guard isPlaying else { return .correct(everyone) }
    return .correct(StepPlan(hostTime: everyone.hostTime, starts: everyone.starts.filter { off.contains($0.id) }))
  }

  private mutating func finished() -> StepVerdict {
    corrections = 0
    return .inStep
  }

  private static func zip2(_ first: Double?, _ second: Double?) -> (Double, Double)? {
    first.flatMap { one in second.map { (one, $0) } }
  }
}
