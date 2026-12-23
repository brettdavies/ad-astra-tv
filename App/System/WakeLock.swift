import UIKit

@MainActor
final class WakeLock {
  static let shared = WakeLock()

  private(set) var reasons: Set<String> = []

  func add(_ reason: String) {
    reasons.insert(reason)
    apply()
  }

  func remove(_ reason: String) {
    reasons.remove(reason)
    apply()
  }

  private func apply() {
    UIApplication.shared.isIdleTimerDisabled = !reasons.isEmpty
  }
}
