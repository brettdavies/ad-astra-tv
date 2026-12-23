import AdAstraCore
import Foundation

public final class ManualTime: TimeSource, @unchecked Sendable {
  private struct Sleeper {
    let id: Int
    let deadline: Date
    let continuation: CheckedContinuation<Void, any Error>
  }

  private let lock = NSLock()
  private var current: Date
  private var sleepers: [Sleeper] = []
  private var nextID = 0

  public init(now: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
    current = now
  }

  public var now: Date {
    lock.withLock { current }
  }

  public var pendingSleepers: Int {
    lock.withLock { sleepers.count }
  }

  public func set(now date: Date) {
    lock.withLock { current = date }
  }

  public func sleep(for seconds: Double) async throws {
    let id = lock.withLock {
      defer { nextID += 1 }
      return nextID
    }
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
        let outcome: Result<Void, any Error>? = lock.withLock {
          if Task.isCancelled { return .failure(CancellationError()) }
          if seconds <= 0 { return .success(()) }
          sleepers.append(Sleeper(id: id, deadline: current.addingTimeInterval(seconds), continuation: continuation))
          return nil
        }
        if let outcome { continuation.resume(with: outcome) }
      }
    } onCancel: {
      let sleeper = lock.withLock { () -> Sleeper? in
        guard let index = sleepers.firstIndex(where: { $0.id == id }) else { return nil }
        return sleepers.remove(at: index)
      }
      sleeper?.continuation.resume(throwing: CancellationError())
    }
  }

  public func advance(by seconds: Double) async {
    let target = lock.withLock { current.addingTimeInterval(seconds) }
    while let due = nextDue(before: target) {
      due.continuation.resume()
      for _ in 0 ..< 20 { await Task.yield() }
    }
    lock.withLock { current = target }
  }

  private func nextDue(before target: Date) -> Sleeper? {
    lock.withLock {
      let due = sleepers.enumerated().filter { $0.element.deadline <= target }
      guard let first = due.min(by: { $0.element.deadline < $1.element.deadline }) else { return nil }
      current = max(current, first.element.deadline)
      return sleepers.remove(at: first.offset)
    }
  }
}
