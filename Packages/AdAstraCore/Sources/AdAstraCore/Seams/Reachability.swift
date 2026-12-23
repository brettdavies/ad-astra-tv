public protocol Reachability: Sendable {
  var isOnline: Bool { get }
  func changes() -> AsyncStream<Bool>
}
