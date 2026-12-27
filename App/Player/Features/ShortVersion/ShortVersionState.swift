import Observation

@MainActor @Observable
final class ShortVersionState {
  private(set) var isBlack = false
  private(set) var name: String?
  private(set) var hint: String?

  func black(_ black: Bool) {
    if black != isBlack { isBlack = black }
  }

  func show(name: String?, hint: String? = nil) {
    if name != self.name { self.name = name }
    if hint != self.hint { self.hint = hint }
  }
}
