import Observation

@MainActor @Observable
final class ShortVersionState {
  private(set) var isBlack = false
  private(set) var name: String?

  func black(_ black: Bool) {
    if black != isBlack { isBlack = black }
  }

  func show(name: String?) {
    if name != self.name { self.name = name }
  }
}
