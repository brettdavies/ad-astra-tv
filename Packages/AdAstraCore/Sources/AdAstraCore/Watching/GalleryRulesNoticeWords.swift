import Foundation
import Observation

@MainActor @Observable
public final class NoticeWords {
  public static let seconds: Double = 15

  public private(set) var isShowing = false

  @ObservationIgnored private let time: any TimeSource
  @ObservationIgnored private let holdsTimers: @MainActor () -> Bool
  @ObservationIgnored private var timer: Task<Void, Never>?

  public init(time: any TimeSource, holdsTimers: @escaping @MainActor () -> Bool) {
    self.time = time
    self.holdsTimers = holdsTimers
  }

  public func show() {
    isShowing = true
    timer?.cancel()
    timer = Task { [weak self, time] in
      do { try await time.sleep(for: Self.seconds) } catch { return }
      guard !Task.isCancelled else { return }
      self?.leave()
    }
  }

  public func hide() {
    timer?.cancel()
    timer = nil
    isShowing = false
  }

  private func leave() {
    guard !holdsTimers() else { return }
    isShowing = false
  }
}
