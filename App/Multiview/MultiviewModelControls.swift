import AdAstraCore

extension MultiviewModel {
  enum OpenFocus { case first, afterPress, stay }

  struct PlayerReturn {
    let video: Video
    let origin: Origin
    let startAt: Double?
  }

  func openAtStart() {
    let first = !services.preferences.multiviewControlsShown
    if first { services.preferences.multiviewControlsShown = true }
    if tiles.count < 2 {
      openControls(.first)
    } else if first {
      isFirstTimeOpen = true
      openControls(.stay)
      requestFocus(soundID.map(MultiviewFocus.tile))
    } else {
      requestFocus(soundID.map(MultiviewFocus.tile))
    }
  }

  func openControls(_ how: OpenFocus) {
    guard !isClosed, !isFullScreen, !controls.isOpen else { return }
    controlsLead = liveLine?.videoID
    liveLine = nil
    lineTimer?.cancel()
    asksToAdd = false
    controls.isOpen = true
    refreshControls()
    noteActivity()
    switch how {
    case .first: requestFocus(firstControlFocus())
    case .afterPress:
      requestFocus(pressFocus())
      if let title = soundID.flatMap(tile)?.video.title { Announcer.post(TileWords.controlsFor(title)) }
    case .stay: break
    }
  }

  func closeControls() {
    guard controls.isOpen, tiles.count > 1 else { return }
    controls.isOpen = false
    controlsLead = nil
    asksToAdd = false
    isFirstTimeOpen = false
    refreshControls()
    noteActivity()
    if focus?.isInControls ?? true { requestFocus(soundID.map(MultiviewFocus.tile)) }
  }

  func closeControlsOnBack() -> Bool {
    guard controls.isOpen, tiles.count > 1 else { return false }
    closeControls()
    return true
  }

  func returnToPlayer() -> PlayerReturn? {
    guard tiles.count == 1, let origin = openedFrom, let tile = tiles.first else { return nil }
    let place = tile.video.isLive ? nil : tile.player.position
    return PlayerReturn(video: tile.video, origin: origin, startAt: place.flatMap { $0 > 0 ? $0 : nil })
  }

  func pressed(_ id: String) -> Bool {
    viewerActed()
    guard let tile = tile(id) else { return false }
    if session.hear(id) { applyToAll() }
    if controls.isOpen {
      refreshControls()
      Announcer.post(TileWords.controlsFor(tile.video.title))
      requestFocus(pressFocus())
      return false
    }
    switch tile.phase {
    case .opening, .playing:
      return true
    case .ended, .cannotPlay:
      openControls(.afterPress)
      return false
    case .reconnecting:
      return false
    }
  }

  func downPressed(on id: String) {
    guard !controls.isOpen, !isFullScreen, let index = session.index(of: id),
          TileLayout.isBottom(index, ofPictures: tiles.count)
    else { return }
    openControls(.first)
  }

  func moved(to id: String) {
    guard !isFullScreen, session.hear(id) else { return }
    applyToAll()
    refreshControls()
  }

  func focusMoved(to new: MultiviewFocus?) {
    let old = focus
    focus = new
    viewerActed()
    guard let new else { return }
    guard case let .tile(id) = new else {
      isArmed = true
      return
    }
    if !isArmed {
      if id == soundID { isArmed = true } else { requestFocus(initialFocus) }
    } else if old?.isInControls == true, id != soundID {
      requestFocus(.tile(soundID ?? id))
    } else {
      moved(to: id)
    }
  }

  func requestFocus(_ target: MultiviewFocus?) {
    guard let target else { return }
    focusSerial += 1
    focusRequest = FocusRequest(target: target, serial: focusSerial)
  }

  func refreshControls() {
    var next = ControlsState(isOpen: controls.isOpen)
    if let tile = soundID.flatMap(tile), let index = session.index(of: tile.id) {
      let picture = tile.soundPicture(canPlayFromStart: canPlayFromStart(tile))
      let replaces = ControlRules.replaces(picture, ofPictures: tiles.count)
      next.subjectID = tile.id
      next.title = tile.video.title
      next.buttons = ControlRules.buttons(for: picture, at: index, of: tiles.count)
      next.selected = ControlRules.selectedMode(ofPictures: tiles.count)
      next.replaces = replaces
      next.heading = ControlRules.heading(
        replacing: replaces ? tile.video.shortTitle ?? tile.video.title : nil, asksToAdd: asksToAdd
      )
      if controls.isOpen { next.row = rowVideos() }
    }
    if next != controls { controls = next }
  }

  var initialFocus: MultiviewFocus? {
    controls.isOpen && !isFirstTimeOpen ? firstControlFocus() : soundID.map(MultiviewFocus.tile)
  }

  func firstControlFocus() -> MultiviewFocus? {
    resolve(ControlRules.firstFocus(rowIsEmpty: controls.row.isEmpty, buttons: controls.buttons))
  }

  func pressFocus() -> MultiviewFocus? {
    let target = ControlRules.targetAfterPress(on: controls.buttons)
    if target == .row, controls.row.isEmpty { return firstControlFocus() }
    return resolve(target)
  }

  var modeFocus: MultiviewFocus? {
    controls.selected.map { .button(ControlRules.button(for: $0)) } ?? firstControlFocus()
  }

  func catalogVideos() -> [Video] {
    guard let catalog = services.catalog.state.catalog else { return [] }
    return VideoList.videos(in: catalog, filters: VideoFilters(), now: services.time.now)
  }

  private func resolve(_ target: ControlTarget?) -> MultiviewFocus? {
    switch target {
    case let .button(button)?: .button(button)
    case .row?: controls.row.first.map { .row($0.id) }
    case nil: nil
    }
  }

  private func rowVideos() -> [Video] {
    guard let catalog = services.catalog.state.catalog else { return [] }
    return ControlRules.row(in: catalog, showing: tiles.map(\.id), lead: controlsLead, now: services.time.now)
  }

  private func canPlayFromStart(_ tile: TileModel) -> Bool {
    guard tile.video.isLive else { return true }
    guard let newest = services.catalog.state.catalog?.videos.first(where: { $0.id == tile.id }) else { return false }
    return newest.state == .ended && newest.streamURL != nil
  }
}
