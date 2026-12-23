public protocol Reachability: Sendable {
  var isOnline: Bool { get }
  /// Yields each change after the call, never the current value; read `isOnline` for that.
  func changes() -> AsyncStream<Bool>
}
