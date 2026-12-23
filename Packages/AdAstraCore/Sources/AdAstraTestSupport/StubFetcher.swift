import AdAstraCore
import Foundation

public final class StubFetcher: Fetcher, @unchecked Sendable {
  public enum Reply: Sendable {
    case file(Data, serverDate: Date? = nil)
    case failure(any Error)
    case hang
  }

  private struct Waiter {
    let id: Int
    let continuation: CheckedContinuation<FetchedFile, any Error>
  }

  private let lock = NSLock()
  private var defaultReply: Reply = .failure(URLError(.notConnectedToInternet))
  private var replies: [URL: Reply] = [:]
  private var waiters: [Waiter] = []
  private var nextID = 0
  private var log: [URL] = []

  public init() {}

  public var requests: [URL] {
    lock.withLock { log }
  }

  public var pendingRequests: Int {
    lock.withLock { waiters.count }
  }

  public func reply(_ reply: Reply, for url: URL? = nil) {
    lock.withLock {
      if let url { replies[url] = reply } else { defaultReply = reply }
    }
  }

  public func answer(_ reply: Reply) {
    let pending = lock.withLock {
      defer { waiters = [] }
      return waiters
    }
    for waiter in pending {
      waiter.continuation.resume(with: Self.outcome(of: reply))
    }
  }

  public func fetch(_ url: URL) async throws -> FetchedFile {
    let reply = lock.withLock {
      log.append(url)
      return replies[url] ?? defaultReply
    }
    if case .hang = reply { return try await waitForAnswer() }
    return try Self.outcome(of: reply).get()
  }

  private static func outcome(of reply: Reply) -> Result<FetchedFile, any Error> {
    switch reply {
    case .file(let data, let serverDate): .success(FetchedFile(data: data, serverDate: serverDate))
    case .failure(let error): .failure(error)
    case .hang: .failure(CancellationError())
    }
  }

  private func waitForAnswer() async throws -> FetchedFile {
    let id = lock.withLock {
      defer { nextID += 1 }
      return nextID
    }
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<FetchedFile, any Error>) in
        let cancelled = lock.withLock { () -> Bool in
          if Task.isCancelled { return true }
          waiters.append(Waiter(id: id, continuation: continuation))
          return false
        }
        if cancelled { continuation.resume(throwing: CancellationError()) }
      }
    } onCancel: {
      let waiter = lock.withLock { () -> Waiter? in
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return nil }
        return waiters.remove(at: index)
      }
      waiter?.continuation.resume(throwing: CancellationError())
    }
  }
}
