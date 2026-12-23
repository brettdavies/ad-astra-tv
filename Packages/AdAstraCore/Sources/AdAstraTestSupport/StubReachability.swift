import AdAstraCore
import Foundation

public final class StubReachability: Reachability, @unchecked Sendable {
  private let lock = NSLock()
  private var online: Bool
  private var listeners: [UUID: AsyncStream<Bool>.Continuation] = [:]

  public init(isOnline: Bool = true) {
    online = isOnline
  }

  public var isOnline: Bool {
    lock.withLock { online }
  }

  public func set(isOnline value: Bool) {
    let targets = lock.withLock { () -> [AsyncStream<Bool>.Continuation] in
      online = value
      return Array(listeners.values)
    }
    for target in targets { target.yield(value) }
  }

  public func changes() -> AsyncStream<Bool> {
    AsyncStream { continuation in
      let id = UUID()
      lock.withLock { listeners[id] = continuation }
      continuation.onTermination = { [weak self] _ in
        self?.lock.withLock { _ = self?.listeners.removeValue(forKey: id) }
      }
    }
  }
}
