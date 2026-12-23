import Foundation

/// An AVPlayer seek can neither be cancelled nor be counted on to finish, so the caller waits on this race instead.
@MainActor
final class SeekRace<Value: Sendable> {
  private var continuation: CheckedContinuation<Value?, Never>?
  private var jobs: [Task<Void, Never>] = []
  private var isDone = false

  func begin(
    _ continuation: CheckedContinuation<Value?, Never>, limit: Double, time: any TimeSource,
    work: @escaping @MainActor () async -> Value
  ) {
    guard !isDone else { return continuation.resume(returning: nil) }
    self.continuation = continuation
    let job = Task { [self] in await finish(work()) }
    let timer = Task { [self] in
      do { try await time.sleep(for: limit) } catch { return }
      finish(nil)
    }
    jobs = [job, timer]
  }

  func finish(_ value: Value?) {
    guard !isDone else { return }
    isDone = true
    for job in jobs { job.cancel() }
    jobs = []
    continuation?.resume(returning: value)
    continuation = nil
  }
}
