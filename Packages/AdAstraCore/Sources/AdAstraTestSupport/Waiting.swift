import Foundation

@MainActor
public func waitUntil(_ condition: @MainActor () -> Bool) async -> Bool {
  for _ in 0 ..< 3000 {
    if condition() { return true }
    try? await Task.sleep(for: .milliseconds(1))
  }
  return condition()
}

@MainActor
public func settle() async {
  for _ in 0 ..< 50 { await Task.yield() }
  try? await Task.sleep(for: .milliseconds(20))
}
