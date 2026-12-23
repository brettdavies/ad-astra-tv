import AdAstraCore
import Foundation
import Network

final class NetworkReachability: Reachability, @unchecked Sendable {
  private let monitor = NWPathMonitor()
  private let lock = NSLock()
  private var online = true
  private var listeners: [UUID: AsyncStream<Bool>.Continuation] = [:]

  init() {
    monitor.pathUpdateHandler = { [weak self] path in
      self?.update(path.status == .satisfied)
    }
    monitor.start(queue: DispatchQueue(label: "NetworkReachability"))
  }

  deinit {
    monitor.cancel()
  }

  var isOnline: Bool {
    lock.withLock { online }
  }

  func changes() -> AsyncStream<Bool> {
    AsyncStream { continuation in
      let id = UUID()
      lock.withLock { listeners[id] = continuation }
      continuation.onTermination = { [weak self] _ in
        self?.lock.withLock { _ = self?.listeners.removeValue(forKey: id) }
      }
    }
  }

  private func update(_ isOnline: Bool) {
    let notified: [AsyncStream<Bool>.Continuation] = lock.withLock {
      guard online != isOnline else { return [] }
      online = isOnline
      return Array(listeners.values)
    }
    for listener in notified { listener.yield(isOnline) }
  }
}
