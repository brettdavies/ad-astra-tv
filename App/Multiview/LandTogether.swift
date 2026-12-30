import AdAstraCore

extension LaunchTogether {
  /// Boosters when every picture has one, otherwise ships when every picture has one.
  var landKind: LandingKind? {
    LandingRules.kind(for: tiles.map(\.video), file: file(of:))
  }

  var canLand: Bool { landKind != nil }

  /// Off, a mode's button turns it on; on, the other mode's button lines the same pictures up again.
  func press(_ button: ControlButton) {
    guard let wanted = button == .launchTogether ? .launch : landKind.map(TogetherMode.land) else { return }
    if isOn { switchMode(to: wanted) } else { turnOn(wanted) }
  }

  private func switchMode(to new: TogetherMode) {
    guard new != mode, TogetherRules.isOffered(for: tiles.map(\.video), mode: new, file: file(of:)) else { return }
    mode = new
    startOver(clock: nil)
    refreshReadout()
  }
}
