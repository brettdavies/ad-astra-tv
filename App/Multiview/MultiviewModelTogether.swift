import AdAstraCore

extension MultiviewModel {
  func performTogether(_ button: ControlButton) {
    switch button {
    case .launchTogether, .landTogether: together.press(button)
    case .liftoff, .landing: together.startAgain()
    case .nextMoment: together.nextMoment()
    default: return
    }
    acted()
  }

  func rowVideos() -> [Video] {
    guard let catalog = services.catalog.state.catalog else { return [] }
    guard together.isOn else {
      return ControlRules.row(
        in: catalog, filters: services.preferences.filters, showing: tiles.map(\.id), lead: controlsLead,
        now: services.time.now
      )
    }
    let candidates = TogetherRules.candidates(
      in: catalog, showing: tiles.map(\.id), now: services.time.now, mode: together.mode
    )
    together.syncRowFiles(candidates)
    return candidates.filter { TogetherRules.zero(of: $0, file: together.file(of: $0), mode: together.mode) != nil }
  }
}
