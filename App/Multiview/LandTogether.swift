import AdAstraCore

extension LaunchTogether {
  /// Boosters when every picture has one, otherwise ships when every picture has one.
  var landKind: LandingKind? {
    LandingRules.kind(for: tiles.map(\.video), file: file(of:))
  }

  var canLand: Bool { landKind != nil }

  /// Off, a mode's button turns it on; the mode in use turns it off; the other mode lines the same pictures up again.
  func press(_ button: ControlButton) {
    switch button {
    case .launchTogether: press(.launch, inUse: mode == .launch)
    case .landTogether: press(landKind.map(TogetherMode.land), inUse: mode.landingKind != nil)
    default: break
    }
  }

  private func press(_ wanted: TogetherMode?, inUse: Bool) {
    if isOn, inUse { return turnOff() }
    guard let wanted else { return }
    if isOn { switchMode(to: wanted) } else { turnOn(wanted) }
  }

  private func switchMode(to new: TogetherMode) {
    guard new != mode, TogetherRules.isOffered(for: tiles.map(\.video), mode: new, file: file(of:)) else { return }
    mode = new
    begin(clock: nil)
    refreshReadout()
  }
}
