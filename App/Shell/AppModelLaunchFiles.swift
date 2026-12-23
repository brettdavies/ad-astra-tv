import AdAstraCore
import Foundation

@MainActor
struct LaunchFileRequests {
  static let keepEndedSeconds: Double = 1800

  private struct Ended {
    let address: URL
    let endedAt: Date
  }

  private var held: [String: URL] = [:]
  private var ended: [String: Ended] = [:]

  var endedIDs: [String] { ended.keys.sorted() }
  var endedAddresses: [String: URL] { ended.mapValues(\.address) }
  var heldIDs: Set<String> { Set(held.keys) }

  func address(of id: String) -> URL? { held[id] }

  mutating func noteEnded(_ id: String, address: URL, at now: Date) {
    ended[id] = Ended(address: address, endedAt: now)
  }

  mutating func expire(now: Date) {
    ended = ended.filter { now.timeIntervalSince($0.value.endedAt) < Self.keepEndedSeconds }
  }

  mutating func sync(to wanted: [String: URL], store: LaunchStore) {
    for (id, address) in wanted where held[id] == nil {
      store.request(launch: id, at: address)
      held[id] = address
    }
    for id in Array(held.keys) where wanted[id] == nil {
      store.release(launch: id)
      held[id] = nil
    }
  }

  mutating func releaseAll(store: LaunchStore) {
    ended = [:]
    sync(to: [:], store: store)
  }
}
