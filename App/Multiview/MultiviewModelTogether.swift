import AdAstraCore

extension MultiviewModel {
  func performTogether(_ button: ControlButton) {
    switch button {
    case .launchTogether, .landTogether:
      if !together.isOn, openedFrom != .launchTogether { beforeMode = LeftOpen.Pictures(self, showing: tiles) }
      together.press(button)
    case .liftoff, .landing: together.startAgain()
    default: return
    }
    acted()
  }

  /// One press follows another here, so the controls stay open for the next.
  func stepToNextMoment() {
    together.nextMoment()
    refreshControls()
    leaveSpentNextMoment()
  }

  /// The button leaves with the last moment. Focus would go to the nearest control, where the next press could add or
  /// remove a video.
  func leaveSpentNextMoment() {
    guard controls.isOpen, together.isOn, focus == .button(.nextMoment), !stillThere(focus) else { return }
    requestFocus(.button(together.mode == .launch ? .liftoff : .landing))
  }

  /// What is live while a mode is on, the one a line has just named first. A mode takes no live picture.
  var broadcast: Video? {
    guard together.isOn, let catalog = services.catalog.state.catalog else { return nil }
    let live = OpeningRules.liveVideos(in: catalog, now: services.time.now)
    return live.first { $0.id == controlsLead } ?? ControlRules.newest(live)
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
    return candidates.filter { TogetherRules.takesPart($0, file: together.file(of: $0), mode: together.mode) }
  }
}
