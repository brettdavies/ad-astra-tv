import Foundation

public struct QualityRules: Sendable, Equatable {
  public static let splitHeight = 1080
  public static let reducedHeight = 720
  public static let forwardBuffer: Double = 10
  public static let stallWindow: Double = 60

  public private(set) var isReduced = false
  private var lastStall: Date?

  public init() {}

  public var maximumHeight: Int { isReduced ? Self.reducedHeight : Self.splitHeight }

  @discardableResult
  public mutating func recordStall(at time: Date) -> Bool {
    defer { lastStall = time }
    guard !isReduced, let lastStall, abs(time.timeIntervalSince(lastStall)) <= Self.stallWindow else { return false }
    isReduced = true
    return true
  }
}
