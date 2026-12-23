import Foundation

public protocol TimeSource: Sendable {
  var now: Date { get }
  func sleep(for seconds: Double) async throws
}

public struct SystemTime: TimeSource {
  public init() {}

  public var now: Date { Date() }

  public func sleep(for seconds: Double) async throws {
    try await Task.sleep(for: .seconds(seconds))
  }
}
