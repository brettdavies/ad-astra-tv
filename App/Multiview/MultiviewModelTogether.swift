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
    if let words = together.comingWords { announce(words) }
    refreshControls()
    leaveSpentButton()
  }

  /// Next Moment leaves with the last moment, and Watch Live with the livestream or the connection. Focus would go to the
  /// nearest control, where the next press could add or remove a video.
  @discardableResult
  func leaveSpentButton() -> Bool {
    guard controls.isOpen, together.isOn, !stillThere(focus),
          focus == .button(.nextMoment) || focus == .button(.watchBroadcast)
    else { return false }
    requestFocus(.button(together.mode == .launch ? .liftoff : .landing))
    return true
  }

  /// What is live while a mode is on, the one a line has just named first. A mode takes no live picture.
  var broadcast: Video? {
    guard together.isOn else { return nil }
    let live = services.offeredLive(at: services.time.now).videos
    return live.first { $0.id == controlsLead } ?? ControlRules.newest(live)
  }

  func rowVideos() -> [Video] {
    guard let catalog = services.catalog.state.catalog else { return [] }
    let back = removedVideo(in: catalog)
    func leading(_ videos: [Video]) -> [Video] {
      Array(((back.map { [$0] } ?? []) + videos.filter { $0.id != back?.id }).prefix(ControlRules.rowLimit))
    }
    guard together.isOn else {
      return leading(ControlRules.row(
        in: catalog, filters: services.preferences.filters, showing: tiles.map(\.id), lead: controlsLead,
        now: services.time.now
      ))
    }
    let candidates = leading(TogetherRules.candidates(
      in: catalog, showing: tiles.map(\.id), now: services.time.now, mode: together.mode
    ))
    together.syncRowFiles(candidates)
    return candidates.filter {
      $0.id == back?.id || TogetherRules.takesPart($0, file: together.file(of: $0), mode: together.mode)
    }
  }

  /// The removed picture's video, whatever the viewer's filters and its age, while it can still be played.
  private func removedVideo(in catalog: Catalog) -> Video? {
    guard let id = removed?.id else { return nil }
    return ControlRules.row(
      in: catalog, filters: VideoFilters(), showing: tiles.map(\.id), lead: id, now: services.time.now
    ).first { $0.id == id }
  }
}
