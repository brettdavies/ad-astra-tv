import Foundation

public final class CorrectedTime: TimeSource, @unchecked Sendable {
  public static let ignoredDifference: Double = 2

  private let base: any TimeSource
  private let lock = NSLock()
  private var offset: Double = 0

  public init(base: any TimeSource) {
    self.base = base
  }

  public var offsetSeconds: Double {
    lock.withLock { offset }
  }

  public var now: Date {
    base.now.addingTimeInterval(offsetSeconds)
  }

  public func sleep(for seconds: Double) async throws {
    try await base.sleep(for: seconds)
  }

  public func observe(serverDate: Date) {
    let difference = serverDate.timeIntervalSince(base.now)
    lock.withLock {
      offset = abs(difference) < Self.ignoredDifference ? 0 : difference
    }
  }
}
