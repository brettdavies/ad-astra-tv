import AdAstraCore

extension MultiviewModel {
  func performTogether(_ button: ControlButton) {
    switch button {
    case .launchTogether: if together.isOn { together.turnOff() } else { together.turnOn() }
    case .liftoff: together.liftoff()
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
    let candidates = TogetherRules.candidates(in: catalog, showing: tiles.map(\.id), now: services.time.now)
    together.syncRowFiles(candidates)
    return candidates.filter { TogetherRules.liftoff(of: $0, file: together.file(of: $0)) != nil }
  }
}
